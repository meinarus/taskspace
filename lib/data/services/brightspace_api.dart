import 'dart:convert';

import 'package:dio/dio.dart';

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
    List<BrightspaceCourse> courses,
  ) async {
    if (!credentials.isComplete) {
      throw const BrightspaceException(BrightspaceFailure.expired);
    }
    if (!RegExp(r'^\d+\.\d+$').hasMatch(leVersion)) _invalid();
    try {
      final rootUri = brightspaceOrigin(origin);
      final root = rootUri.origin;
      final items = <BrightspaceCourseworkItem>[];
      final partialCourseIds = <String>{};
      for (final course in courses) {
        final dropboxUnavailable = await _loadAssignments(
          root,
          leVersion,
          credentials,
          course,
          items,
        );
        final quizzesUnavailable = await _loadQuizzes(
          rootUri,
          leVersion,
          credentials,
          course,
          items,
        );
        if (dropboxUnavailable || quizzesUnavailable) {
          partialCourseIds.add(course.id);
        }
      }
      return BrightspaceCourseworkResult(
        origin: root,
        items: items,
        partialCourseIds: partialCourseIds,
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
  ) async {
    final data = await _get(
      root,
      '/d2l/api/le/$leVersion/${course.id}/dropbox/folders/',
      credentials,
      allowUnavailable: true,
    );
    if (data == null) return true;
    if (data is! List) _invalid();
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
  ) async {
    var path = '/d2l/api/le/$leVersion/${course.id}/quizzes/';
    Map<String, String>? query;
    final visited = <String>{path};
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
    final response = await _client.get<dynamic>(
      '$origin$path',
      queryParameters: query,
      options: Options(
        headers: {
          'Accept': 'application/json',
          'Cookie': credentials.cookieHeader,
        },
        followRedirects: false,
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 20),
      ),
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
      throw const BrightspaceException(BrightspaceFailure.denied);
    }
    if (status == 429 || status >= 500) {
      throw const BrightspaceException(BrightspaceFailure.network);
    }
    if (status != 200) _invalid();
    return body is String ? jsonDecode(body) : body;
  }

  static String? _id(Object? value) {
    final text = value?.toString();
    return text != null && RegExp(r'^\d+$').hasMatch(text) ? text : null;
  }

  static Never _invalid() =>
      throw const BrightspaceException(BrightspaceFailure.invalidResponse);
}
