import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/data/services/brightspace_api.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';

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
    expect(adapter.requests, hasLength(4));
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
}
