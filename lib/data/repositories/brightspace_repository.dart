import 'dart:convert';

import '../../domain/models/brightspace_account.dart';
import '../../domain/models/brightspace_coursework.dart';
import '../services/brightspace_api.dart';
import '../services/brightspace_storage.dart';

class BrightspaceRepository {
  BrightspaceRepository({required this._api, required this._storage});

  final BrightspaceApi _api;
  final BrightspaceStorage _storage;

  Future<BrightspaceAccount?> readAccount() async => (await _read())?.account;

  Future<BrightspaceAccount> connect(
    String address,
    BrightspaceCredentials credentials,
  ) async {
    final origin = brightspaceOrigin(address).origin;
    final result = await _api.load(origin, credentials);
    final previous = await _read();
    final sameAccount =
        previous?.account.origin == origin &&
        previous?.account.userId == result.userId;
    final stored = _StoredConnection(
      account: BrightspaceAccount(
        origin: origin,
        userId: result.userId,
        displayName: result.displayName,
        courses: result.courses,
        semesterDetailsUnavailable: result.semesterDetailsUnavailable,
        selectedCourseIds: sameAccount
            ? previous!.account.selectedCourseIds
            : {},
        lastSyncedAt: sameAccount ? previous?.account.lastSyncedAt : null,
        autoSyncEnabled: sameAccount
            ? (previous?.account.autoSyncEnabled ?? true)
            : true,
      ),
      credentials: credentials,
      lpVersion: result.lpVersion,
      leVersion: result.leVersion,
    );
    await _write(stored);
    return stored.account;
  }

  Future<BrightspaceAccount> refreshCourses() async {
    final stored = await _requiredConnection();
    final credentials = stored.credentials;
    if (credentials == null) {
      throw const BrightspaceException(BrightspaceFailure.expired);
    }
    try {
      final result = await _api.load(stored.account.origin, credentials);
      if (result.userId != stored.account.userId) {
        throw const BrightspaceException(BrightspaceFailure.expired);
      }
      final refreshed = _StoredConnection(
        account: BrightspaceAccount(
          origin: stored.account.origin,
          userId: result.userId,
          displayName: result.displayName,
          courses: result.courses,
          semesterDetailsUnavailable: result.semesterDetailsUnavailable,
          selectedCourseIds: stored.account.selectedCourseIds,
          lastSyncedAt: stored.account.lastSyncedAt,
          autoSyncEnabled: stored.account.autoSyncEnabled,
        ),
        credentials: credentials,
        lpVersion: result.lpVersion,
        leVersion: result.leVersion,
      );
      await _write(refreshed);
      return refreshed.account;
    } on BrightspaceException catch (error) {
      if (error.kind == BrightspaceFailure.expired) {
        await _write(
          _StoredConnection(
            account: stored.account.copyWith(needsReconnect: true),
            lpVersion: stored.lpVersion,
            leVersion: stored.leVersion,
          ),
        );
      }
      rethrow;
    }
  }

  Future<BrightspaceCourseworkResult> fetchSelectedCoursework() async {
    final stored = await _requiredConnection();
    final credentials = stored.credentials;
    if (credentials == null) {
      throw const BrightspaceException(BrightspaceFailure.expired);
    }
    final selectedCourses = stored.account.courses
        .where((course) => stored.account.selectedCourseIds.contains(course.id))
        .toList();
    if (selectedCourses.isEmpty) {
      return BrightspaceCourseworkResult(
        origin: stored.account.origin,
        items: const [],
      );
    }
    try {
      return await _api.loadCoursework(
        stored.account.origin,
        stored.leVersion,
        credentials,
        selectedCourses,
        userId: stored.account.userId,
      );
    } on BrightspaceException catch (error) {
      if (error.kind == BrightspaceFailure.expired) {
        await _write(
          _StoredConnection(
            account: stored.account.copyWith(needsReconnect: true),
            lpVersion: stored.lpVersion,
            leVersion: stored.leVersion,
          ),
        );
      }
      rethrow;
    }
  }

  Future<BrightspaceAccount> recordSync(DateTime syncedAt) async {
    final stored = await _requiredConnection();
    final updated = _StoredConnection(
      account: stored.account.copyWith(lastSyncedAt: syncedAt),
      credentials: stored.credentials,
      lpVersion: stored.lpVersion,
      leVersion: stored.leVersion,
    );
    await _write(updated);
    return updated.account;
  }

  Future<BrightspaceAccount> setAutoSyncEnabled(bool enabled) async {
    final stored = await _requiredConnection();
    final updated = _StoredConnection(
      account: stored.account.copyWith(autoSyncEnabled: enabled),
      credentials: stored.credentials,
      lpVersion: stored.lpVersion,
      leVersion: stored.leVersion,
    );
    await _write(updated);
    return updated.account;
  }

  Future<BrightspaceAccount> saveSelection(Set<String> ids) async {
    final stored = await _requiredConnection();
    final available = stored.account.courses.map((course) => course.id).toSet();
    if (!available.containsAll(ids)) {
      throw const BrightspaceException(BrightspaceFailure.invalidResponse);
    }
    final updated = _StoredConnection(
      account: stored.account.copyWith(selectedCourseIds: ids),
      credentials: stored.credentials,
      lpVersion: stored.lpVersion,
      leVersion: stored.leVersion,
    );
    await _write(updated);
    return updated.account;
  }

  Future<void> disconnect() async {
    try {
      await _storage.delete();
    } catch (_) {
      throw const BrightspaceException(BrightspaceFailure.storage);
    }
  }

  Future<_StoredConnection> _requiredConnection() async =>
      await _read() ??
      (throw const BrightspaceException(BrightspaceFailure.expired));

  Future<_StoredConnection?> _read() async {
    try {
      final value = await _storage.read();
      if (value == null) return null;
      final data = jsonDecode(value) as Map<String, dynamic>;
      if (data['version'] != 1) throw const FormatException();
      final rawCookies = data['cookies'] as Map<String, dynamic>?;
      final credentials = rawCookies == null
          ? null
          : BrightspaceCredentials(rawCookies.cast<String, String>());
      if (credentials != null && !credentials.isComplete) {
        throw const FormatException();
      }
      final account = BrightspaceAccount(
        origin: brightspaceOrigin(data['origin'] as String).origin,
        userId: data['userId'] as String,
        displayName: data['displayName'] as String,
        courses: (data['courses'] as List<dynamic>).map((value) {
          final course = value as Map<String, dynamic>;
          return BrightspaceCourse(
            id: course['id'] as String,
            name: course['name'] as String,
            code: course['code'] as String,
            pinnedAt: DateTime.tryParse(course['pinnedAt'] as String? ?? ''),
            semesters: List.unmodifiable(
              (course['semesters'] as List<dynamic>? ?? []).map((value) {
                final semester = value as Map<String, dynamic>;
                return BrightspaceSemester(
                  id: semester['id'] as String,
                  name: semester['name'] as String,
                );
              }),
            ),
          );
        }).toList(),
        selectedCourseIds: (data['selectedCourseIds'] as List<dynamic>)
            .cast<String>()
            .toSet(),
        needsReconnect: credentials == null,
        semesterDetailsUnavailable:
            data['semesterDetailsUnavailable'] as bool? ?? false,
        lastSyncedAt: DateTime.tryParse(data['lastSyncedAt'] as String? ?? '')
            ?.toLocal(),
        autoSyncEnabled: data['autoSyncEnabled'] as bool? ?? true,
      );
      return _StoredConnection(
        account: account,
        credentials: credentials,
        lpVersion: data['lpVersion'] as String,
        leVersion: data['leVersion'] as String,
      );
    } catch (_) {
      throw const BrightspaceException(BrightspaceFailure.storage);
    }
  }

  Future<void> _write(_StoredConnection stored) async {
    try {
      await _storage.write(
        jsonEncode({
          'version': 1,
          'origin': stored.account.origin,
          'userId': stored.account.userId,
          'displayName': stored.account.displayName,
          'courses': [
            for (final course in stored.account.courses)
              {
                'id': course.id,
                'name': course.name,
                'code': course.code,
                'pinnedAt': course.pinnedAt?.toUtc().toIso8601String(),
                'semesters': [
                  for (final semester in course.semesters)
                    {'id': semester.id, 'name': semester.name},
                ],
              },
          ],
          'selectedCourseIds': stored.account.selectedCourseIds.toList()
            ..sort(),
          'cookies': stored.credentials?.cookies,
          'lpVersion': stored.lpVersion,
          'leVersion': stored.leVersion,
          'semesterDetailsUnavailable':
              stored.account.semesterDetailsUnavailable,
          'lastSyncedAt': stored.account.lastSyncedAt
              ?.toUtc()
              .toIso8601String(),
          'autoSyncEnabled': stored.account.autoSyncEnabled,
        }),
      );
    } catch (_) {
      throw const BrightspaceException(BrightspaceFailure.storage);
    }
  }
}

class _StoredConnection {
  const _StoredConnection({
    required this.account,
    this.credentials,
    required this.lpVersion,
    required this.leVersion,
  });
  final BrightspaceAccount account;
  final BrightspaceCredentials? credentials;
  final String lpVersion;
  final String leVersion;
}
