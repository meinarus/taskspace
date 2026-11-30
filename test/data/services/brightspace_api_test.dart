import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/data/services/brightspace_api.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';

import '../../support/brightspace_fakes.dart';

class FixtureAdapter implements HttpClientAdapter {
  FixtureAdapter(this.respond);
  final ResponseBody Function(RequestOptions) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody json(Object data) => ResponseBody.fromString(
  jsonEncode(data),
  200,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);
Map<String, Object> enrollment(int id, String name, {bool accessible = true}) =>
    {
      'OrgUnit': {'Id': id, 'Name': name, 'Code': 'CODE$id'},
      'Access': {'CanAccess': accessible},
    };

Matcher failure(BrightspaceFailure kind) =>
    isA<BrightspaceException>().having((error) => error.kind, 'kind', kind);

void main() {
  test(
    'Loads pins and multiple semesters in batches of no more than 25 courses',
    () async {
      final batches = <List<String>>[];
      final api = BrightspaceApi(
        client: Dio()
          ..httpClientAdapter = FixtureAdapter((request) {
            if (request.path.endsWith('/versions/')) {
              return json([
                {'ProductCode': 'lp', 'LatestVersion': '1.100'},
                {'ProductCode': 'le', 'LatestVersion': '1.100'},
              ]);
            }
            if (request.path.endsWith('/whoami')) {
              return json({'Identifier': 42});
            }
            if (request.path.endsWith('/myenrollments/')) {
              return json({
                'Items': [
                  for (var id = 1; id <= 51; id++)
                    {
                      ...enrollment(id, 'Course $id'),
                      if (id == 51) 'PinDate': '2026-11-20T08:00:00Z',
                    },
                ],
                'PagingInfo': {'HasMoreItems': false},
              });
            }
            expect(request.uri.path, '/d2l/api/lp/1.100/courses/parents');
            final ids = (request.queryParameters['orgUnitIdsCSV'] as String)
                .split(',');
            batches.add(ids);
            return json([
              for (final id in ids)
                {
                  'CourseOfferingId': int.parse(id),
                  'Semesters': [
                    {'Identifier': '7', 'Name': 'SY: 2627-1st Semester'},
                    {'Identifier': '8', 'Name': 'SY: 2627-2nd Semester'},
                  ],
                },
            ]);
          }),
      );
      addTearDown(api.close);
      final result = await api.load('https://school.example', testCredentials);
      expect(batches.map((batch) => batch.length), [25, 25, 1]);
      expect(batches.expand((batch) => batch).toSet(), hasLength(51));
      expect(result.courses.first.id, '51');
      expect(result.courses.first.isPinned, isTrue);
      expect(result.courses.where((course) => course.isPinned), hasLength(1));
      expect(
        result.courses.every((course) => course.semesters.length == 2),
        isTrue,
      );
      expect(result.semesterDetailsUnavailable, isFalse);
    },
  );

  for (final status in [403, 404, 429, 503]) {
    test('Semester HTTP $status keeps course selection available', () async {
      final api = BrightspaceApi(
        client: Dio()
          ..httpClientAdapter = FixtureAdapter((request) {
            if (request.path.endsWith('/versions/')) {
              return json([
                {'ProductCode': 'lp', 'LatestVersion': '1.55'},
                {'ProductCode': 'le', 'LatestVersion': '1.82'},
              ]);
            }
            if (request.path.endsWith('/whoami')) {
              return json({'Identifier': 42});
            }
            if (request.path.endsWith('/myenrollments/')) {
              return json({
                'Items': [
                  {
                    ...enrollment(101, 'Course'),
                    'PinDate': '2026-11-20T08:00:00Z',
                  },
                ],
                'PagingInfo': {'HasMoreItems': false},
              });
            }
            return ResponseBody.fromString('{}', status);
          }),
      );
      addTearDown(api.close);
      final result = await api.load('https://school.example', testCredentials);
      expect(result.courses.single.isPinned, isTrue);
      expect(result.courses.single.semesters, isEmpty);
      expect(result.semesterDetailsUnavailable, isTrue);
    });
  }

  test(
    'Session expiry during semester lookup still requires reconnect',
    () async {
      final api = BrightspaceApi(
        client: Dio()
          ..httpClientAdapter = FixtureAdapter((request) {
            if (request.path.endsWith('/versions/')) {
              return json([
                {'ProductCode': 'lp', 'LatestVersion': '1.55'},
                {'ProductCode': 'le', 'LatestVersion': '1.82'},
              ]);
            }
            if (request.path.endsWith('/whoami')) {
              return json({'Identifier': 42});
            }
            if (request.path.endsWith('/myenrollments/')) {
              return json({
                'Items': [enrollment(101, 'Course')],
                'PagingInfo': {'HasMoreItems': false},
              });
            }
            return ResponseBody.fromString('{}', 401);
          }),
      );
      addTearDown(api.close);
      await expectLater(
        api.load('https://school.example', testCredentials),
        throwsA(failure(BrightspaceFailure.expired)),
      );
    },
  );

  test('Discovers separate product versions and paginates accessible, unpinned courses', () async {
    final adapter = FixtureAdapter((request) {
      expect(request.method, 'GET');
      expect(request.uri.host, 'school.example');
      expect(request.followRedirects, isFalse);
      expect(request.headers['Cookie'], testCredentials.cookieHeader);
      if (request.path.endsWith('/versions/')) {
        return json([
          {'ProductCode': 'lp', 'LatestVersion': '1.49'},
          {'ProductCode': 'le', 'LatestVersion': '1.100'},
        ]);
      }
      if (request.path.endsWith('/whoami')) {
        expect(request.path, contains('/lp/1.49/'));
        return json({
          'Identifier': 42,
          'FirstName': 'Test',
          'LastName': 'Student',
        });
      }
      if (request.path.endsWith('/courses/parentorgunits')) {
        return json([
          {
            'CourseOfferingId': 101,
            'Semester': {'Identifier': '7', 'Name': 'SY: 2627-1st Semester'},
          },
          {'CourseOfferingId': 102, 'Semester': null},
        ]);
      }
      expect(request.uri.path, '/d2l/api/lp/1.49/enrollments/myenrollments/');
      expect(request.queryParameters['orgUnitTypeId'], '3');
      if (!request.queryParameters.containsKey('bookmark')) {
        return json({
          'Items': [
            enrollment(101, 'Software Engineering'),
            enrollment(999, 'Hidden', accessible: false),
          ],
          'PagingInfo': {'HasMoreItems': true, 'Bookmark': 'next&?/page'},
        });
      }
      expect(request.queryParameters['bookmark'], 'next&?/page');
      return json({
        'Items': [
          enrollment(102, 'Algorithms'),
          enrollment(101, 'Software Engineering'),
        ],
        'PagingInfo': {'HasMoreItems': false},
      });
    });
    final api = BrightspaceApi(client: Dio()..httpClientAdapter = adapter);
    addTearDown(api.close);
    final result = await api.load('https://school.example', testCredentials);
    expect(result.userId, '42');
    expect(result.displayName, 'Test Student');
    expect(result.leVersion, '1.100');
    expect(result.courses.map((course) => course.id), ['102', '101']);
    expect(result.courses.first.semesters, isEmpty);
    expect(result.courses.last.semesters.single.name, 'SY: 2627-1st Semester');
    expect(result.semesterDetailsUnavailable, isFalse);
    expect(adapter.requests, hasLength(5));
  });

  for (final (status, contentType, body, kind) in [
    (401, 'application/json', '{}', BrightspaceFailure.expired),
    (302, 'text/html', '', BrightspaceFailure.expired),
    (200, 'text/html', '<html>Sign in</html>', BrightspaceFailure.expired),
    (403, 'application/json', '{}', BrightspaceFailure.denied),
    (429, 'application/json', '{}', BrightspaceFailure.network),
    (503, 'text/html', '<html>Unavailable</html>', BrightspaceFailure.network),
    (200, 'application/json', 'not json', BrightspaceFailure.invalidResponse),
    (200, 'application/json', '{}', BrightspaceFailure.invalidResponse),
  ]) {
    test('Handles HTTP $status with $contentType safely', () async {
      final api = BrightspaceApi(
        client: Dio()
          ..httpClientAdapter = FixtureAdapter(
            (request) => ResponseBody.fromString(
              body,
              status,
              headers: {
                Headers.contentTypeHeader: [contentType],
              },
            ),
          ),
      );
      addTearDown(api.close);
      await expectLater(
        api.load('https://school.example', testCredentials),
        throwsA(failure(kind)),
      );
    });
  }

  test(
    'Rejects repeated pagination bookmarks instead of saving a partial list',
    () async {
      final api = BrightspaceApi(
        client: Dio()
          ..httpClientAdapter = FixtureAdapter((request) {
            if (request.path.endsWith('/versions/')) {
              return json([
                {'ProductCode': 'lp', 'LatestVersion': '1.49'},
                {'ProductCode': 'le', 'LatestVersion': '1.82'},
              ]);
            }
            if (request.path.endsWith('/whoami')) {
              return json({'Identifier': 42});
            }
            return json({
              'Items': <Object>[],
              'PagingInfo': {'HasMoreItems': true, 'Bookmark': 'repeated'},
            });
          }),
      );
      addTearDown(api.close);
      await expectLater(
        api.load('https://school.example', testCredentials),
        throwsA(failure(BrightspaceFailure.invalidResponse)),
      );
    },
  );

  test('Network exceptions do not expose session headers', () async {
    final api = BrightspaceApi(
      client: Dio()
        ..httpClientAdapter = FixtureAdapter(
          (request) => throw DioException(
            requestOptions: request,
            type: DioExceptionType.connectionTimeout,
          ),
        ),
    );
    addTearDown(api.close);
    try {
      await api.load('https://school.example', testCredentials);
      fail('Expected a connection failure');
    } on BrightspaceException catch (error) {
      expect(error.kind, BrightspaceFailure.network);
      expect(error.toString(), isNot(contains('test-session')));
    }
  });

  test('Normalizes copied Brightspace URLs and rejects unsafe origins', () {
    expect(
      brightspaceOrigin('school.example/d2l/home/123').origin,
      'https://school.example',
    );
    for (final address in [
      '',
      'http://school.example',
      'https://user:password@school.example',
      'javascript:alert(1)',
      'https://school.example?token=x',
      'https://school.example:8080',
    ]) {
      expect(() => brightspaceOrigin(address), throwsFormatException);
    }
  });

  test(
    'Only accepts the two session cookies and prevents header injection',
    () {
      final credentials = BrightspaceCredentials({
        'd2lSessionVal': 'bad\r\nHeader:value',
        'd2lSecureSessionVal': 'safe',
        'unrelated': 'secret',
      });
      expect(credentials.isComplete, isFalse);
      expect(credentials.cookies.keys, ['d2lSecureSessionVal']);
    },
  );

  test('Loads assignments and paginated quizzes while skipping hidden or inactive items', () async {
    final api = BrightspaceApi(
      client: Dio()
        ..httpClientAdapter = FixtureAdapter((request) {
          if (request.uri.path == '/d2l/api/le/1.82/101/dropbox/folders/') {
            return json([
              {
                'Id': 11,
                'Name': '  Lab Report 1  ',
                'Instructions': {
                  'Text': 'Upload PDF.',
                  'Html': '<p>Upload PDF.</p>',
                },
                'DueDate': '2026-12-01T23:59:00.000Z',
                'IsHidden': false,
              },
              {'Id': 12, 'Name': 'Hidden Folder', 'IsHidden': true},
            ]);
          }
          if (request.uri.path == '/d2l/api/le/1.82/101/quizzes/') {
            if (request.queryParameters['bookmark'] == 'page2') {
              return json({
                'Objects': [
                  {
                    'QuizId': 22,
                    'Name': 'Quiz 2',
                    'IsActive': true,
                    'DueDate': null,
                    'Description': {
                      'Text': {
                        'Text': '',
                        'Html': '<p>Covers <b>chapters 3 &amp; 4</b>.</p>',
                      },
                      'IsDisplayed': true,
                    },
                  },
                  {'QuizId': 23, 'Name': 'Draft Quiz', 'IsActive': false},
                ],
                'Next': null,
              });
            }
            return json({
              'Objects': [
                {
                  'QuizId': 21,
                  'Name': 'Quiz 1',
                  'IsActive': true,
                  'DueDate': '2026-11-28T15:00:00.000Z',
                  'Description': {
                    'Text': {'Text': 'Hidden description'},
                    'IsDisplayed': false,
                  },
                },
              ],
              'Next': '/d2l/api/le/1.82/101/quizzes/?bookmark=page2',
            });
          }
          return ResponseBody.fromString('{}', 404);
        }),
    );
    addTearDown(api.close);

    final result = await api.loadCoursework(
      'https://school.example',
      '1.82',
      testCredentials,
      const [BrightspaceCourse(id: '101', name: 'Software Engineering')],
      userId: '42',
    );

    expect(result.partialCourseIds, isEmpty);
    expect(result.items, hasLength(3));
    expect(result.items[0].kind, BrightspaceItemKind.assignment);
    expect(result.items[0].itemId, '11');
    expect(result.items[0].title, 'Lab Report 1');
    expect(result.items[0].notes, 'Upload PDF.');
    expect(result.items[0].dueAt, DateTime.utc(2026, 12, 1, 23, 59).toLocal());
    expect(result.items[1].kind, BrightspaceItemKind.quiz);
    expect(result.items[1].itemId, '21');
    expect(result.items[1].notes, isEmpty);
    expect(result.items[2].kind, BrightspaceItemKind.quiz);
    expect(result.items[2].itemId, '22');
    expect(result.items[2].notes, 'Covers chapters 3 & 4.');
  });

  test(
    'Marks unavailable course tools as partial without failing other courses',
    () async {
      final api = BrightspaceApi(
        client: Dio()
          ..httpClientAdapter = FixtureAdapter((request) {
            if (request.uri.path == '/d2l/api/le/1.82/101/dropbox/folders/') {
              return ResponseBody.fromString('{}', 403);
            }
            if (request.uri.path == '/d2l/api/le/1.82/101/quizzes/') {
              return json({
                'Objects': [
                  {'QuizId': 31, 'Name': 'Midterm Quiz', 'IsActive': true},
                ],
                'Next': null,
              });
            }
            if (request.uri.path == '/d2l/api/le/1.82/102/dropbox/folders/') {
              return json([
                {'Id': 41, 'Name': 'Problem Set 1'},
              ]);
            }
            if (request.uri.path == '/d2l/api/le/1.82/102/quizzes/') {
              return json({'Objects': <Object>[], 'Next': null});
            }
            return ResponseBody.fromString('{}', 404);
          }),
      );
      addTearDown(api.close);

      final result = await api.loadCoursework(
        'https://school.example',
        '1.82',
        testCredentials,
        const [
          BrightspaceCourse(id: '101', name: 'Course 101'),
          BrightspaceCourse(id: '102', name: 'Course 102'),
        ],
        userId: '42',
      );

      expect(result.partialCourseIds, {'101'});
      expect(result.items.map((item) => item.title), [
        'Midterm Quiz',
        'Problem Set 1',
      ]);
    },
  );

  test('Reads confirmed submissions and only the connected student’s finished attempts', () async {
    const completed = '2026-11-25T11:30:00Z';
    const coursePath = '/d2l/api/le/1.82/101';
    final adapter = FixtureAdapter((request) {
      switch (request.uri.path) {
        case '$coursePath/dropbox/folders/':
          return json([
            {'Id': 11, 'Name': 'Submitted lab', 'CompletionType': '0'},
            {'Id': 12, 'Name': 'Pending lab', 'SubmissionType': '1'},
            {'Id': 13, 'Name': 'In-person lab', 'CompletionType': '2'},
          ]);
        case '$coursePath/dropbox/folders/11/submissions/mysubmissions/':
          return json([
            {
              'Submissions': [
                {'SubmissionDate': completed},
              ],
            },
          ]);
        case '$coursePath/dropbox/folders/12/submissions/mysubmissions/':
          return json([
            {
              'Submissions': [
                {'SubmissionDate': null},
              ],
            },
          ]);
        case '$coursePath/quizzes/':
          return json({
            'Objects': [
              {'QuizId': 21, 'Name': 'Finished quiz'},
              {'QuizId': 22, 'Name': 'Open quiz'},
              {'QuizId': 23, 'Name': 'Quiz with restricted attempts'},
            ],
            'Next': null,
          });
        case '$coursePath/quizzes/21/attempts/':
          if (request.queryParameters['bookmark'] == 'page2') {
            return json({
              'Objects': [
                {'QuizId': 21, 'UserId': 42, 'Completed': completed},
              ],
              'Next': null,
            });
          }
          return json({
            'Objects': [
              {'QuizId': 21, 'UserId': 42, 'Completed': null},
            ],
            'Next': '?bookmark=page2&userId=99',
          });
        case '$coursePath/quizzes/22/attempts/':
          return json({
            'Objects': [
              {'QuizId': 22, 'UserId': 42, 'Completed': null},
              {'QuizId': 22, 'UserId': 99, 'Completed': completed},
            ],
            'Next': null,
          });
        case '$coursePath/quizzes/23/attempts/':
        case '/d2l/lms/quizzing/user/quiz_submissions.d2l':
          return ResponseBody.fromString('{}', 403);
        default:
          throw StateError('Unexpected request to ${request.uri.path}');
      }
    });
    final api = BrightspaceApi(client: Dio()..httpClientAdapter = adapter);
    addTearDown(api.close);

    final result = await api.loadCoursework(
      'https://school.example',
      '1.82',
      testCredentials,
      const [BrightspaceCourse(id: '101', name: 'Software Engineering')],
      userId: '42',
    );

    final completedAt = DateTime.parse(completed).toLocal();
    expect(
      {for (final item in result.items) item.itemId: item.completedAt},
      {
        '11': completedAt,
        '12': null,
        '13': null,
        '21': completedAt,
        '22': null,
        '23': null,
      },
    );
    expect(result.partialCourseIds, isEmpty);
    expect(result.completionUnavailableCourseIds, {'101'});
    final attemptRequests = adapter.requests.where(
      (request) => request.uri.path.endsWith('/attempts/'),
    );
    expect(
      attemptRequests.map((request) => request.queryParameters['userId']),
      ['42', '42', '42', '42'],
    );
    expect(
      adapter.requests.any(
        (request) => request.uri.path.contains('/folders/13/'),
      ),
      isFalse,
    );
  });

  test(
    'Checks the learner’s matching submission history when the API is denied',
    () async {
      const coursePath = '/d2l/api/le/1.82/101';
      const listPath = '/d2l/lms/dropbox/user/folders_list.d2l';
      const historyPath = '/d2l/lms/dropbox/user/folders_history.d2l';
      ResponseBody page(String markup) => ResponseBody.fromString(
        markup,
        200,
        headers: {
          Headers.contentTypeHeader: ['text/html; charset=utf-8'],
        },
      );
      String historyRow(String url, String count) =>
          '<tr><td class="d_gt"><a href="$url">$count</a></td></tr>';

      final adapter = FixtureAdapter((request) {
        switch (request.uri.path) {
          case '$coursePath/dropbox/folders/':
            return json([
              for (var id = 11; id <= 16; id++)
                {'Id': id, 'Name': 'Lab $id', 'CompletionType': 0},
            ]);
          case '$coursePath/dropbox/folders/16/submissions/mysubmissions/':
            return json(<Object>[]);
          case '$coursePath/quizzes/':
            return json({'Objects': <Object>[], 'Next': null});
          case listPath:
            return page('''
            <table>
              ${historyRow('$historyPath?db=11&amp;grpid=0&amp;isprv=0&amp;bp=0&amp;ou=101', '2 Submissions, 2 Files')}
              ${historyRow('$historyPath?db=12&amp;grpid=9&amp;isprv=0&amp;ou=101', '1 Submission')}
              ${historyRow('$historyPath?db=13&amp;grpid=0&amp;isprv=0&amp;ou=101', '1 Submission')}
              ${historyRow('https://other.example$historyPath?db=14&amp;grpid=0&amp;isprv=0&amp;ou=101', '1 Submission')}
              ${historyRow('$historyPath?db=15&amp;grpid=0&amp;isprv=0&amp;ou=999', '1 Submission')}
              ${historyRow('$historyPath?db=16&amp;grpid=0&amp;isprv=0&amp;ou=101', '1 Submission')}
            </table>
          ''');
          case historyPath:
            final id = request.uri.queryParameters['db'];
            if (id == '11' || id == '12') {
              return page('''
              <table>
                <tr>
                  <td class="d_gn d_gt"><label>12345</label></td>
                  <td class="d_gt">
                    ${id == '11' ? '<span class="dfl"><a href="/d2l/common/viewFile.d2lfile/Database/54321/Lab.pdf?ou=101">Lab.pdf</a></span>' : 'Text submission'}
                  </td>
                  <td class="d_gn d_gt"><label>Oct 1, 2026 10:19 PM</label><br></td>
                </tr>
              </table>
            ''');
            }
            if (id == '13') {
              return page('''
              <table>
                <tr><th>Submission ID</th><th>Submission</th><th>Date Submitted</th></tr>
                <tr><td colspan="3">No submissions</td></tr>
              </table>
            ''');
            }
            throw StateError('Unexpected history lookup');
          default:
            if (request.uri.path.endsWith('/submissions/mysubmissions/')) {
              return ResponseBody.fromString('{}', 403);
            }
            throw StateError('Unexpected request to ${request.uri.path}');
        }
      });
      final api = BrightspaceApi(client: Dio()..httpClientAdapter = adapter);
      addTearDown(api.close);

      final before = DateTime.now();
      final result = await api.loadCoursework(
        'https://school.example',
        '1.82',
        testCredentials,
        const [BrightspaceCourse(id: '101', name: 'Software Engineering')],
        userId: '42',
      );
      final after = DateTime.now();
      final dates = {
        for (final item in result.items) item.itemId: item.completedAt,
      };
      for (final id in ['11', '12']) {
        final completedAt = dates[id]!;
        expect(completedAt.isBefore(before), isFalse);
        expect(completedAt.isAfter(after), isFalse);
      }
      for (final id in ['13', '14', '15', '16']) {
        expect(
          dates[id],
          isNull,
          reason: 'Lab $id has no confirmed submission',
        );
      }
      expect(result.completionUnavailableCourseIds, {'101'});
      expect(
        adapter.requests.where((request) => request.uri.path == listPath),
        hasLength(1),
      );
      final historyRequests = adapter.requests.where(
        (request) => request.uri.path == historyPath,
      );
      expect(
        historyRequests.map((request) => request.uri.queryParameters['db']),
        ['11', '12', '13'],
      );
      expect(
        historyRequests.map((request) => request.uri.queryParameters['grpid']),
        ['0', '9', '0'],
      );
      for (final request in historyRequests) {
        expect(request.uri.origin, 'https://school.example');
        expect(request.followRedirects, isFalse);
      }
    },
  );

  test('Confirms matching quiz submission links after the attempts API denies access', () async {
    const root = '/d2l/api/le/1.82';
    const submissions = '/d2l/lms/quizzing/user/quiz_submissions.d2l';
    const attempt = '/d2l/lms/quizzing/user/quiz_submissions_attempt.d2l';
    String attemptLink(String url, String query) =>
        '<tr><td><a href="$url?$query">Attempt</a></td><td></td></tr>';
    final adapter = FixtureAdapter((request) {
      final uri = request.uri;
      switch (uri.path) {
        case '$root/101/dropbox/folders/':
        case '$root/102/dropbox/folders/':
          return json(<Object>[]);
        case '$root/101/quizzes/':
          return json([
            for (var id = 21; id <= 25; id++)
              {'QuizId': id, 'Name': 'Quiz $id'},
          ]);
        case '$root/102/quizzes/':
          return json([
            {'QuizId': 31, 'Name': 'Quiz 31'},
          ]);
        case '$root/101/quizzes/21/attempts/':
          return ResponseBody.fromString(
            '{"detail":"Not authorized for [ orgUnitId: 101, securityVariableName: Quizzing.GradeAttempts ]"}',
            403,
          );
        case '$root/102/quizzes/31/attempts/':
          return json({
            'Objects': [
              {'QuizId': 31, 'UserId': 42, 'Completed': '2026-11-25T11:30:00Z'},
            ],
            'Next': null,
          });
        case submissions:
          final id = uri.queryParameters['qi'];
          if (id == '25') return ResponseBody.fromString('', 302);
          final rows = switch (id) {
            '21' || '22' => attemptLink(
              attempt,
              'isprv=&amp;qi=$id&amp;ai=221&amp;ou=101&amp;fromSubmissionsList=1',
            ),
            '23' =>
              attemptLink(
                    'https://other.example$attempt',
                    'qi=23&amp;ai=100&amp;ou=101&amp;fromSubmissionsList=1',
                  ) +
                  attemptLink(
                    attempt,
                    'qi=99&amp;ai=101&amp;ou=101&amp;fromSubmissionsList=1',
                  ) +
                  attemptLink(
                    attempt,
                    'qi=23&amp;ai=102&amp;ou=999&amp;fromSubmissionsList=1',
                  ) +
                  attemptLink(
                    attempt,
                    'qi=23&amp;ai=0&amp;ou=101&amp;fromSubmissionsList=1',
                  ) +
                  attemptLink(attempt, 'qi=23&amp;ai=103&amp;ou=101'),
            '24' => '<tr><td>Attempt 1</td></tr>',
            _ => throw StateError('Unexpected quiz submissions page'),
          };
          return ResponseBody.fromString(
            '<table>$rows</table>',
            200,
            headers: {
              Headers.contentTypeHeader: ['text/html; charset=utf-8'],
            },
          );
        default:
          throw StateError('Unexpected request to ${uri.path}');
      }
    });
    final api = BrightspaceApi(client: Dio()..httpClientAdapter = adapter);
    addTearDown(api.close);

    final before = DateTime.now();
    final result = await api.loadCoursework(
      'https://school.example',
      '1.82',
      testCredentials,
      const [
        BrightspaceCourse(id: '101', name: 'Course 101'),
        BrightspaceCourse(id: '102', name: 'Course 102'),
      ],
      userId: '42',
    );
    final after = DateTime.now();
    final dates = {
      for (final item in result.items) item.itemId: item.completedAt,
    };
    for (final id in ['21', '22']) {
      final completed = dates[id]!;
      expect(completed.isBefore(before), isFalse);
      expect(completed.isAfter(after), isFalse);
    }
    for (final id in ['23', '24', '25']) {
      expect(dates[id], isNull);
    }
    expect(dates['31'], DateTime.utc(2026, 11, 25, 11, 30).toLocal());
    expect(result.completionUnavailableCourseIds, {'101'});
    expect(
      adapter.requests
          .map((request) => request.uri.path)
          .where((path) => path.endsWith('/attempts/')),
      ['$root/101/quizzes/21/attempts/', '$root/102/quizzes/31/attempts/'],
    );
    expect(
      adapter.requests.any((request) => request.uri.path == attempt),
      isFalse,
    );
    final submissionRequests = adapter.requests.where(
      (request) => request.uri.path == submissions,
    );
    expect(
      submissionRequests.map((request) => request.uri.queryParameters['qi']),
      ['21', '22', '23', '24', '25'],
    );
    for (final request in submissionRequests) {
      expect(request.uri.queryParameters['ou'], '101');
      expect(request.followRedirects, isFalse);
    }
  });

  test('Rejects cross-origin quiz pagination links and expiry', () async {
    final crossOriginApi = BrightspaceApi(
      client: Dio()
        ..httpClientAdapter = FixtureAdapter((request) {
          if (request.uri.path.endsWith('/dropbox/folders/')) {
            return json(<Object>[]);
          }
          return json({
            'Objects': <Object>[],
            'Next': 'https://evil.example/d2l/api/le/1.82/101/quizzes/?p=2',
          });
        }),
    );
    addTearDown(crossOriginApi.close);
    await expectLater(
      crossOriginApi.loadCoursework(
        'https://school.example',
        '1.82',
        testCredentials,
        const [BrightspaceCourse(id: '101', name: 'Course 101')],
        userId: '42',
      ),
      throwsA(failure(BrightspaceFailure.invalidResponse)),
    );

    final expiredApi = BrightspaceApi(
      client: Dio()
        ..httpClientAdapter = FixtureAdapter(
          (_) => ResponseBody.fromString(
            '<html>Login</html>',
            200,
            headers: {
              Headers.contentTypeHeader: ['text/html'],
            },
          ),
        ),
    );
    addTearDown(expiredApi.close);
    await expectLater(
      expiredApi.loadCoursework(
        'https://school.example',
        '1.82',
        testCredentials,
        const [BrightspaceCourse(id: '101', name: 'Course 101')],
        userId: '42',
      ),
      throwsA(failure(BrightspaceFailure.expired)),
    );
  });
}
