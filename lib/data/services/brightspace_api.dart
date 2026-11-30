import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import '../../domain/models/brightspace_account.dart';
import '../../domain/models/brightspace_coursework.dart';

class BrightspaceCredentials {
  BrightspaceCredentials(Map<String, String> cookies)
    : cookies = Map.unmodifiable({
        for (final name in ['d2lSessionVal', 'd2lSecureSessionVal'])
          if (cookies[name] case final String value
              when value.isNotEmpty && !RegExp(r'[;\r\n]').hasMatch(value))
            name: value,
      });

  final Map<String, String> cookies;
  bool get isComplete => cookies.length == 2;
  String get cookieHeader =>
      cookies.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');
}

class BrightspaceApiResult {
  const BrightspaceApiResult({
    required this.userId,
    required this.displayName,
    required this.lpVersion,
    required this.leVersion,
    required this.courses,
    this.semesterDetailsUnavailable = false,
  });

  final String userId;
  final String displayName;
  final String lpVersion;
  final String leVersion;
  final List<BrightspaceCourse> courses;
  final bool semesterDetailsUnavailable;
}

class BrightspaceApi {
  BrightspaceApi({Dio? client}) : _client = client ?? Dio() {
    _client.options.connectTimeout = const Duration(seconds: 20);
  }

  final Dio _client;
  static const _assignmentsPage = '/d2l/lms/dropbox/user/folders_list.d2l';
  static const _historyPage = '/d2l/lms/dropbox/user/folders_history.d2l';
  static const _quizSubmissionsPage =
      '/d2l/lms/quizzing/user/quiz_submissions.d2l';
  static const _quizAttemptPage =
      '/d2l/lms/quizzing/user/quiz_submissions_attempt.d2l';
  static final _submissionId = RegExp(r'^[1-9]\d*$');
  static final _submittedDate = RegExp(r'\d.*\d[:.]\d{2}');
  static final _quizAttemptsPermission = RegExp(
    r'securityVariableName:\s*Quizzing\.GradeAttempts(?=\s|\]|$)',
  );

  void close() => _client.close();

  Future<BrightspaceApiResult> load(
    String origin,
    BrightspaceCredentials credentials,
  ) async {
    if (!credentials.isComplete) {
      throw const BrightspaceException(BrightspaceFailure.expired);
    }
    try {
      final root = brightspaceOrigin(origin).origin;
      final versions = await _get(root, '/d2l/api/versions/', credentials);
      if (versions is! List) _invalid();
      String version(String code) {
        for (final item in versions) {
          if (item is Map && item['ProductCode'] == code) {
            final latest = item['LatestVersion'];
            if (latest is String && RegExp(r'^\d+\.\d+$').hasMatch(latest)) {
              return latest;
            }
          }
        }
        return _invalid();
      }

      final lp = version('lp');
      final le = version('le');
      final user = await _get(
        root,
        '/d2l/api/lp/$lp/users/whoami',
        credentials,
      );
      if (user is! Map || _id(user['Identifier']) == null) _invalid();
      final userMap = user;
      final name = [userMap['FirstName'], userMap['LastName']]
          .whereType<String>()
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty)
          .join(' ');
      final courses = <String, BrightspaceCourse>{};
      final bookmarks = <String>{};
      String? bookmark;
      do {
        final page = await _get(
          root,
          '/d2l/api/lp/$lp/enrollments/myenrollments/',
          credentials,
          query: {'orgUnitTypeId': '3', 'bookmark': ?bookmark},
        );
        if (page is! Map ||
            page['Items'] is! List ||
            page['PagingInfo'] is! Map) {
          _invalid();
        }
        final pageMap = page;
        for (final item in pageMap['Items'] as List) {
          if (item is! Map ||
              item['OrgUnit'] is! Map ||
              item['Access'] is! Map) {
            _invalid();
          }
          final enrollment = item;
          final unit = enrollment['OrgUnit'] as Map;
          if ((enrollment['Access'] as Map)['CanAccess'] != true) continue;
          final id = _id(unit['Id']);
          final title = unit['Name'];
          if (id == null || title is! String || title.trim().isEmpty) {
            _invalid();
          }
          courses[id] = BrightspaceCourse(
            id: id,
            name: title.trim(),
            code: unit['Code'] is String ? unit['Code'] as String : '',
            pinnedAt: enrollment['PinDate'] is String
                ? DateTime.tryParse(enrollment['PinDate'] as String)
                : null,
          );
        }
        final paging = pageMap['PagingInfo'] as Map;
        if (paging['HasMoreItems'] == false) break;
        if (paging['HasMoreItems'] != true ||
            paging['Bookmark'] is! String ||
            (paging['Bookmark'] as String).isEmpty) {
          _invalid();
        }
        bookmark = paging['Bookmark'] as String;
        if (!bookmarks.add(bookmark)) _invalid();
      } while (true);
      final semesterDetailsUnavailable = await _loadSemesters(
        root,
        lp,
        credentials,
        courses,
      );
      final sorted = courses.values.toList()
        ..sort((a, b) {
          if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      return BrightspaceApiResult(
        userId: _id(userMap['Identifier'])!,
        displayName: name.isEmpty ? 'Brightspace account' : name,
        lpVersion: lp,
        leVersion: le,
        courses: sorted,
        semesterDetailsUnavailable: semesterDetailsUnavailable,
      );
    } on BrightspaceException {
      rethrow;
    } on DioException {
      // Do not expose Dio's request options, which contain the session header.
      throw const BrightspaceException(BrightspaceFailure.network);
    } on FormatException {
      throw const BrightspaceException(BrightspaceFailure.invalidResponse);
    }
  }

  Future<BrightspaceCourseworkResult> loadCoursework(
    String origin,
    String leVersion,
    BrightspaceCredentials credentials,
    List<BrightspaceCourse> courses, {
    required String userId,
  }) async {
    if (!credentials.isComplete) {
      throw const BrightspaceException(BrightspaceFailure.expired);
    }
    if (!RegExp(r'^\d+\.\d+$').hasMatch(leVersion)) _invalid();
    if (_id(userId) == null) _invalid();
    try {
      final rootUri = brightspaceOrigin(origin);
      final root = rootUri.origin;
      final items = <BrightspaceCourseworkItem>[];
      final partialCourseIds = <String>{};
      final completionChecks = _CompletionChecks();
      for (final course in courses) {
        final dropboxUnavailable = await _loadAssignments(
          root,
          leVersion,
          credentials,
          course,
          items,
          completionChecks,
        );
        final quizzesUnavailable = await _loadQuizzes(
          rootUri,
          leVersion,
          credentials,
          course,
          items,
          completionChecks,
          userId,
        );
        if (dropboxUnavailable || quizzesUnavailable) {
          partialCourseIds.add(course.id);
        }
      }
      return BrightspaceCourseworkResult(
        origin: root,
        items: items,
        partialCourseIds: partialCourseIds,
        completionUnavailableCourseIds: completionChecks.unavailableCourses,
      );
    } on BrightspaceException {
      rethrow;
    } on DioException {
      // Do not expose Dio's request options, which contain the session header.
      throw const BrightspaceException(BrightspaceFailure.network);
    } on FormatException {
      throw const BrightspaceException(BrightspaceFailure.invalidResponse);
    }
  }

  Future<bool> _loadAssignments(
    String root,
    String leVersion,
    BrightspaceCredentials credentials,
    BrightspaceCourse course,
    List<BrightspaceCourseworkItem> out,
    _CompletionChecks completionChecks,
  ) async {
    final data = await _get(
      root,
      '/d2l/api/le/$leVersion/${course.id}/dropbox/folders/',
      credentials,
      allowUnavailable: true,
    );
    if (data == null) return true;
    if (data is! List) _invalid();
    Future<Map<String, Uri>>? historyLinks;
    for (final entry in data) {
      if (entry is! Map) _invalid();
      if (entry['IsHidden'] == true) continue;
      final id = _id(entry['Id']);
      final name = entry['Name'];
      if (id == null || name is! String || name.trim().isEmpty) _invalid();
      out.add(
        BrightspaceCourseworkItem(
          courseId: course.id,
          courseName: course.name,
          itemId: id,
          kind: BrightspaceItemKind.assignment,
          title: name.trim(),
          notes: _richText(
            entry['Instructions'] ?? entry['CustomInstructions'],
          ),
          dueAt: _parseDate(entry['DueDate']),
          completedAt: _isSubmissionBased(entry)
              ? await completionChecks.read(
                  course.id,
                  () => _assignmentCompletedAt(
                    root,
                    leVersion,
                    course.id,
                    id,
                    credentials,
                    historyLink: () async {
                      final links = await (historyLinks ??=
                          _loadAssignmentHistoryLinks(
                            root,
                            course.id,
                            credentials,
                          ));
                      return links[id];
                    },
                  ),
                )
              : null,
        ),
      );
    }
    return false;
  }

  Future<bool> _loadQuizzes(
    Uri rootUri,
    String leVersion,
    BrightspaceCredentials credentials,
    BrightspaceCourse course,
    List<BrightspaceCourseworkItem> out,
    _CompletionChecks completionChecks,
    String userId,
  ) async {
    var path = '/d2l/api/le/$leVersion/${course.id}/quizzes/';
    Map<String, String>? query;
    final visited = <String>{path};
    var attemptsDeniedForCourse = false;
    while (true) {
      final page = await _get(
        rootUri.origin,
        path,
        credentials,
        query: query,
        allowUnavailable: true,
      );
      if (page == null) return true;
      final List<dynamic> objects;
      final Object? next;
      if (page is List) {
        objects = page;
        next = null;
      } else if (page is Map && page['Objects'] is List) {
        objects = page['Objects'] as List;
        next = page['Next'];
      } else {
        _invalid();
      }
      for (final entry in objects) {
        if (entry is! Map) _invalid();
        if (entry['IsActive'] == false) continue;
        final id = _id(entry['QuizId'] ?? entry['Id']);
        final name = entry['Name'];
        if (id == null || name is! String || name.trim().isEmpty) _invalid();
        out.add(
          BrightspaceCourseworkItem(
            courseId: course.id,
            courseName: course.name,
            itemId: id,
            kind: BrightspaceItemKind.quiz,
            title: name.trim(),
            notes: _quizDescription(entry['Description']),
            dueAt: _parseDate(entry['DueDate']),
            completedAt: await completionChecks.read(course.id, () async {
              if (!attemptsDeniedForCourse) {
                try {
                  return await _quizCompletedAt(
                    rootUri,
                    leVersion,
                    course.id,
                    id,
                    userId,
                    credentials,
                  );
                } on BrightspaceException catch (error) {
                  if (error.kind != BrightspaceFailure.denied) rethrow;
                  attemptsDeniedForCourse = error is _QuizAttemptsDenied;
                }
              }
              return _quizSubmissionsCompletedAt(
                rootUri,
                course.id,
                id,
                credentials,
              );
            }),
          ),
        );
      }
      if (next == null) break;
      if (next is! String) _invalid();
      final trimmedNext = next.trim();
      if (trimmedNext.isEmpty) break;
      final nextUri = Uri.tryParse(trimmedNext);
      if (nextUri == null) _invalid();
      if (nextUri.hasScheme || nextUri.hasAuthority) {
        if (nextUri.scheme != 'https' ||
            nextUri.host.toLowerCase() != rootUri.host ||
            (nextUri.hasPort && nextUri.port != 443)) {
          _invalid();
        }
      }
      if (!nextUri.path.startsWith('/d2l/api/')) _invalid();
      final pageKey = '${nextUri.path}?${nextUri.query}';
      if (!visited.add(pageKey)) _invalid();
      path = nextUri.path;
      query = nextUri.queryParameters.isEmpty ? null : nextUri.queryParameters;
    }
    return false;
  }

  static bool _isSubmissionBased(Map<dynamic, dynamic> folder) {
    // Brightspace serializes these enum values as strings on some versions.
    final completionType = folder['CompletionType']?.toString();
    if (completionType != null) return completionType == '0';
    return const {'0', '1', '4'}.contains(folder['SubmissionType']?.toString());
  }

  Future<DateTime?> _assignmentCompletedAt(
    String root,
    String version,
    String courseId,
    String folderId,
    BrightspaceCredentials credentials, {
    required Future<Uri?> Function() historyLink,
  }) async {
    final Object? groups;
    try {
      groups = await _get(
        root,
        '/d2l/api/le/$version/$courseId/dropbox/folders/$folderId/submissions/mysubmissions/',
        credentials,
      );
    } on BrightspaceException catch (error) {
      if (error.kind != BrightspaceFailure.denied) rethrow;
      final link = await historyLink();
      if (link == null) rethrow;
      final history = await _getHtml(link, credentials);
      if (history == null || !_hasAssignmentSubmission(history)) rethrow;
      // The history page displays a local time without a time zone.
      return DateTime.now();
    }
    if (groups is! List) _invalid();
    DateTime? earliest;
    for (final group in groups) {
      if (group is! Map || group['Submissions'] is! List) _invalid();
      for (final submission in group['Submissions'] as List) {
        if (submission is! Map) _invalid();
        final date = _parseDate(submission['SubmissionDate']);
        if (date != null && (earliest == null || date.isBefore(earliest))) {
          earliest = date;
        }
      }
    }
    return earliest;
  }

  Future<Map<String, Uri>> _loadAssignmentHistoryLinks(
    String root,
    String courseId,
    BrightspaceCredentials credentials,
  ) async {
    final list = Uri.parse('$root$_assignmentsPage')
        .replace(queryParameters: {'ou': courseId, 'isprv': '0'});
    final page = await _getHtml(list, credentials);
    if (page == null) return const {};

    final links = <String, Uri>{};
    for (final anchor in page.querySelectorAll('tr td a[href]')) {
      final href = Uri.tryParse(anchor.attributes['href']!);
      if (href == null) continue;
      final link = list.resolveUri(href);
      if (link.scheme != list.scheme ||
          link.host != list.host ||
          link.port != list.port ||
          link.userInfo.isNotEmpty ||
          link.path != _historyPage) {
        continue;
      }
      final parameters = link.queryParametersAll;
      final folderId = _id(parameters['db']?.singleOrNull);
      if (folderId != null &&
          parameters['ou']?.singleOrNull == courseId &&
          parameters['isprv']?.singleOrNull == '0') {
        links[folderId] = link;
      }
    }
    return links;
  }

  bool _hasAssignmentSubmission(Document history) {
    for (final row in history.querySelectorAll('tr')) {
      final cells = row.children;
      if (cells.length < 3 ||
          cells[0].localName != 'td' ||
          !cells[0].classes.contains('d_gn') ||
          cells[2].localName != 'td' ||
          !cells[2].classes.contains('d_gn')) {
        continue;
      }
      final id = cells[0].querySelector('label')?.text.trim();
      final submitted = cells[2].querySelector('label')?.text.trim();
      if (id != null &&
          _submissionId.hasMatch(id) &&
          submitted != null &&
          _submittedDate.hasMatch(submitted)) {
        return true;
      }
    }
    return false;
  }

  Future<Document?> _getHtml(
    Uri uri,
    BrightspaceCredentials credentials,
  ) async {
    final response = await _request(
      uri.toString(),
      credentials,
      accept: 'text/html',
    );
    final Object? body = response.data;
    if (response.statusCode != 200 ||
        body is! String ||
        !(response.headers.value('content-type') ?? '').contains('text/html')) {
      return null;
    }
    return html.parse(body);
  }

  Future<DateTime?> _quizCompletedAt(
    Uri root,
    String version,
    String courseId,
    String quizId,
    String userId,
    BrightspaceCredentials credentials,
  ) async {
    final path = '/d2l/api/le/$version/$courseId/quizzes/$quizId/attempts/';
    final endpoint = root.replace(path: path);
    var query = {'userId': userId};
    final visited = <String>{Uri(queryParameters: query).query};
    while (true) {
      final page = await _get(root.origin, path, credentials, query: query);
      if (page is! Map || page['Objects'] is! List) _invalid();
      for (final attempt in page['Objects'] as List) {
        if (attempt is! Map) _invalid();
        if (_id(attempt['UserId']) != userId ||
            _id(attempt['QuizId']) != quizId) {
          continue;
        }
        final date = _parseDate(attempt['Completed']);
        if (date != null) return date;
      }
      final next = page['Next'];
      if (next == null || next is String && next.trim().isEmpty) return null;
      if (next is! String) _invalid();
      final link = Uri.tryParse(next.trim());
      if (link == null) _invalid();
      final uri = endpoint.resolveUri(link);
      if (uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.origin != root.origin ||
          uri.path != path) {
        _invalid();
      }
      query = {...uri.queryParameters, 'userId': userId};
      if (!visited.add(Uri(queryParameters: query).query)) _invalid();
    }
  }

  Future<DateTime> _quizSubmissionsCompletedAt(
    Uri root,
    String courseId,
    String quizId,
    BrightspaceCredentials credentials,
  ) async {
    final submissions = root.replace(
      path: _quizSubmissionsPage,
      queryParameters: {'qi': quizId, 'ou': courseId},
    );
    final page = await _getHtml(submissions, credentials);
    if (page != null) {
      for (final anchor in page.querySelectorAll('tr td a[href]')) {
        final href = Uri.tryParse(anchor.attributes['href']!);
        if (href == null) continue;
        final link = submissions.resolveUri(href);
        if (link.scheme != root.scheme ||
            link.host != root.host ||
            link.port != root.port ||
            link.userInfo.isNotEmpty ||
            link.path != _quizAttemptPage) {
          continue;
        }
        final parameters = link.queryParametersAll;
        final attemptId = parameters['ai']?.singleOrNull;
        if (parameters['ou']?.singleOrNull == courseId &&
            parameters['qi']?.singleOrNull == quizId &&
            parameters['fromSubmissionsList']?.singleOrNull == '1' &&
            attemptId != null &&
            _submissionId.hasMatch(attemptId)) {
          // The submissions list confirms completion without a timestamp.
          return DateTime.now();
        }
      }
    }
    throw const BrightspaceException(BrightspaceFailure.denied);
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw == null) return null;
    if (raw is! String) _invalid();
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) _invalid();
    return parsed.toLocal();
  }

  static String _quizDescription(Object? raw) {
    if (raw == null) return '';
    if (raw is! Map) _invalid();
    if (raw['IsDisplayed'] == false) return '';
    return _richText(raw['Text'] ?? raw);
  }

  static String _richText(Object? raw) {
    if (raw == null) return '';
    if (raw is String) return raw.trim();
    if (raw is! Map) _invalid();
    final text = raw['Text'];
    if (text is String && text.trim().isNotEmpty) return text.trim();
    if (text is Map) return _richText(text);
    final html = raw['Html'];
    if (html is String && html.trim().isNotEmpty) return _stripHtml(html);
    return '';
  }

  static String _stripHtml(String html) {
    final withBreaks = html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</(p|div|li|h\d)>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '');
    return withBreaks
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  Future<bool> _loadSemesters(
    String root,
    String lp,
    BrightspaceCredentials credentials,
    Map<String, BrightspaceCourse> courses,
  ) async {
    final parts = lp.split('.').map(int.parse).toList();
    final supportsMultiple = parts[0] > 1 || parts[0] == 1 && parts[1] >= 55;
    final route = supportsMultiple ? 'parents' : 'parentorgunits';
    final ids = courses.keys.toList();
    var unavailable = false;
    // Brightspace accepts at most 25 course IDs per parent lookup.
    for (var offset = 0; offset < ids.length; offset += 25) {
      final batch = ids.skip(offset).take(25).toSet();
      try {
        final data = await _get(
          root,
          '/d2l/api/lp/$lp/courses/$route',
          credentials,
          query: {'orgUnitIdsCSV': batch.join(',')},
          allowUnavailable: true,
        );
        if (data == null) {
          unavailable = true;
          continue;
        }
        if (data is! List) _invalid();
        final parsed = <String, List<BrightspaceSemester>>{};
        for (final item in data) {
          if (item is! Map) _invalid();
          final courseId = _id(item['CourseOfferingId']);
          if (courseId == null || !batch.contains(courseId)) _invalid();
          if (!item.containsKey(supportsMultiple ? 'Semesters' : 'Semester')) {
            _invalid();
          }
          final Object? raw = supportsMultiple
              ? item['Semesters']
              : item['Semester'];
          final List<dynamic> semesters;
          if (raw == null) {
            semesters = [];
          } else if (supportsMultiple && raw is List) {
            semesters = raw;
          } else if (!supportsMultiple && raw is Map) {
            semesters = [raw];
          } else {
            _invalid();
          }
          final terms = <String, BrightspaceSemester>{};
          for (final semester in semesters) {
            if (semester is! Map) _invalid();
            final id = _id(semester['Identifier']);
            final name = semester['Name'];
            if (id == null || name is! String || name.trim().isEmpty) {
              _invalid();
            }
            terms[id] = BrightspaceSemester(id: id, name: name.trim());
          }
          parsed[courseId] = terms.values.toList();
        }
        if (!parsed.keys.toSet().containsAll(batch)) unavailable = true;
        for (final entry in parsed.entries) {
          courses[entry.key] = courses[entry.key]!.withSemesters(entry.value);
        }
      } on BrightspaceException catch (error) {
        if (error.kind == BrightspaceFailure.expired) rethrow;
        unavailable = true;
      } on DioException {
        unavailable = true;
      } on FormatException {
        unavailable = true;
      }
    }
    return unavailable;
  }

  Future<Object?> _get(
    String origin,
    String path,
    BrightspaceCredentials credentials, {
    Map<String, String>? query,
    bool allowUnavailable = false,
  }) async {
    final response = await _request(
      '$origin$path',
      credentials,
      accept: 'application/json',
      query: query,
    );
    final status = response.statusCode ?? 0;
    final Object? body = response.data;
    if (status == 401 ||
        (status >= 300 && status < 400) ||
        (status == 200 &&
            ((response.headers.value('content-type') ?? '').contains(
                  'text/html',
                ) ||
                body is String && body.trimLeft().startsWith('<')))) {
      throw const BrightspaceException(BrightspaceFailure.expired);
    }
    if (allowUnavailable && (status == 403 || status == 404)) return null;
    if (status == 403) {
      if (body is String && _quizAttemptsPermission.hasMatch(body)) {
        throw const _QuizAttemptsDenied();
      }
      throw const BrightspaceException(BrightspaceFailure.denied);
    }
    if (status == 429 || status >= 500) {
      throw const BrightspaceException(BrightspaceFailure.network);
    }
    if (status != 200) _invalid();
    return body is String ? jsonDecode(body) : body;
  }

  Future<Response<dynamic>> _request(
    String url,
    BrightspaceCredentials credentials, {
    required String accept,
    Map<String, String>? query,
  }) => _client.get<dynamic>(
    url,
    queryParameters: query,
    options: Options(
      headers: {'Accept': accept, 'Cookie': credentials.cookieHeader},
      followRedirects: false,
      validateStatus: (_) => true,
      responseType: ResponseType.plain,
      sendTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 20),
    ),
  );

  static String? _id(Object? value) {
    final text = value?.toString();
    return text != null && RegExp(r'^\d+$').hasMatch(text) ? text : null;
  }

  static Never _invalid() =>
      throw const BrightspaceException(BrightspaceFailure.invalidResponse);
}

class _QuizAttemptsDenied extends BrightspaceException {
  const _QuizAttemptsDenied() : super(BrightspaceFailure.denied);
}

class _CompletionChecks {
  final unavailableCourses = <String>{};
  bool _retryNextSync = false;

  Future<DateTime?> read(
    String courseId,
    Future<DateTime?> Function() lookup,
  ) async {
    if (!_retryNextSync) {
      try {
        return await lookup();
      } on BrightspaceException catch (error) {
        if (error.kind == BrightspaceFailure.expired) rethrow;
        _retryNextSync = error.kind == BrightspaceFailure.network;
      } on DioException {
        _retryNextSync = true;
      } on FormatException {
        // A malformed completion response does not prevent coursework import.
      }
    }
    unavailableCourses.add(courseId);
    return null;
  }
}
