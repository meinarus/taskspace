import 'dart:convert';

import 'package:dio/dio.dart';

import '../../domain/models/brightspace_account.dart';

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
  });

  final String userId;
  final String displayName;
  final String lpVersion;
  final String leVersion;
  final List<BrightspaceCourse> courses;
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
      final sorted = courses.values.toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return BrightspaceApiResult(
        userId: _id(userMap['Identifier'])!,
        displayName: name.isEmpty ? 'Brightspace account' : name,
        lpVersion: lp,
        leVersion: le,
        courses: sorted,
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

  Future<Object?> _get(
    String origin,
    String path,
    BrightspaceCredentials credentials, {
    Map<String, String>? query,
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
