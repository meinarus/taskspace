import 'dart:convert';
import 'dart:math';

import '../../domain/models/brightspace_account.dart';
import '../../domain/models/brightspace_coursework.dart';
import '../services/brightspace_api.dart';
import '../services/brightspace_storage.dart';
import '../services/taskspace_mutex.dart';

class BrightspaceRepository {
  BrightspaceRepository({
    required this._api,
    required this._storage,
    TaskspaceMutex? mutex,
  }) : _mutex = mutex ?? sharedBrightspaceMutex;

  final BrightspaceApi _api;
  final BrightspaceStorage _storage;
  final TaskspaceMutex _mutex;

  TaskspaceMutex get mutex => _mutex;

  Future<BrightspaceAccount?> readAccount() async => (await _read())?.account;

  Future<BrightspaceAccount> connect(
    String address,
    BrightspaceCredentials credentials,
  ) async {
    final origin = brightspaceOrigin(address).origin;
    final result = await _api.load(origin, credentials);
    return _mutex.synchronized(() async {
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
          importFolders: sameAccount
              ? (previous?.account.importFolders ??
                    const BrightspaceImportFolders())
              : const BrightspaceImportFolders(),
          connectionToken: _generateConnectionToken(),
        ),
        credentials: credentials,
        lpVersion: result.lpVersion,
        leVersion: result.leVersion,
      );
      await _write(stored);
      return stored.account;
    });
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
      return await _mutex.synchronized(() async {
        final current = await _read();
        if (current == null || !_matchesConnection(current, stored.account)) {
          throw const BrightspaceException(BrightspaceFailure.expired);
        }
        final refreshed = _StoredConnection(
          account: BrightspaceAccount(
            origin: current.account.origin,
            userId: result.userId,
            displayName: result.displayName,
            courses: result.courses,
            semesterDetailsUnavailable: result.semesterDetailsUnavailable,
            selectedCourseIds: current.account.selectedCourseIds,
            lastSyncedAt: current.account.lastSyncedAt,
            autoSyncEnabled: current.account.autoSyncEnabled,
            importFolders: current.account.importFolders,
            connectionToken: current.account.connectionToken,
          ),
          credentials: current.credentials ?? credentials,
          lpVersion: result.lpVersion,
          leVersion: result.leVersion,
        );
        await _write(refreshed);
        return refreshed.account;
      });
    } on BrightspaceException catch (error) {
      if (error.kind == BrightspaceFailure.expired) {
        await markNeedsReconnectIfTokenMatches(
          origin: stored.account.origin,
          userId: stored.account.userId,
          connectionToken: stored.account.connectionToken,
        );
      }
      rethrow;
    }
  }

  Future<BrightspaceCourseworkResult> fetchSelectedCoursework({
    String? expectedOrigin,
    String? expectedUserId,
    String? expectedConnectionToken,
    bool markExpiredOnFailure = true,
  }) async {
    final stored = await _requiredConnection();
    if ((expectedOrigin != null && stored.account.origin != expectedOrigin) ||
        (expectedUserId != null && stored.account.userId != expectedUserId) ||
        (expectedConnectionToken != null &&
            stored.account.connectionToken != expectedConnectionToken)) {
      throw const BrightspaceException(BrightspaceFailure.expired);
    }
    final credentials = stored.credentials;
    if (credentials == null) {
      throw const BrightspaceException(BrightspaceFailure.expired);
    }
    final selectedCourses = stored.account.selectedCourses;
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
      if (error.kind == BrightspaceFailure.expired && markExpiredOnFailure) {
        await markNeedsReconnectIfTokenMatches(
          origin: stored.account.origin,
          userId: stored.account.userId,
          connectionToken: stored.account.connectionToken,
        );
      }
      rethrow;
    }
  }

  Future<bool> markNeedsReconnectIfTokenMatches({
    required String origin,
    required String userId,
    required String connectionToken,
  }) => _mutex.synchronized(() async {
    final current = await _read();
    if (current == null ||
        !_matchesIdentity(
          current.account,
          origin: origin,
          userId: userId,
          connectionToken: connectionToken,
        )) {
      return false;
    }
    await _write(
      _StoredConnection(
        account: current.account.copyWith(needsReconnect: true),
        lpVersion: current.lpVersion,
        leVersion: current.leVersion,
      ),
    );
    return true;
  });

  Future<BrightspaceAccount> recordSync(DateTime syncedAt) =>
      _mutex.synchronized(() async {
        final stored = await _requiredConnection();
        final updated = _StoredConnection(
          account: stored.account.copyWith(lastSyncedAt: syncedAt),
          credentials: stored.credentials,
          lpVersion: stored.lpVersion,
          leVersion: stored.leVersion,
        );
        await _write(updated);
        return updated.account;
      });

  Future<BrightspaceAccount?> recordSyncIfTokenMatches(
    DateTime syncedAt, {
    required String origin,
    required String userId,
    required String connectionToken,
  }) => _mutex.synchronized(() async {
    final stored = await _read();
    if (stored == null ||
        !_matchesIdentity(
          stored.account,
          origin: origin,
          userId: userId,
          connectionToken: connectionToken,
        )) {
      return null;
    }
    final updated = _StoredConnection(
      account: stored.account.copyWith(lastSyncedAt: syncedAt),
      credentials: stored.credentials,
      lpVersion: stored.lpVersion,
      leVersion: stored.leVersion,
    );
    await _write(updated);
    return updated.account;
  });

  Future<BrightspaceAccount> setAutoSyncEnabled(bool enabled) =>
      _mutex.synchronized(() async {
        final stored = await _requiredConnection();
        final updated = _StoredConnection(
          account: stored.account.copyWith(autoSyncEnabled: enabled),
          credentials: stored.credentials,
          lpVersion: stored.lpVersion,
          leVersion: stored.leVersion,
        );
        await _write(updated);
        return updated.account;
      });

  Future<BrightspaceAccount> saveSelection(Set<String> ids) =>
      _mutex.synchronized(() async {
        final stored = await _requiredConnection();
        final available = stored.account.courses
            .map((course) => course.id)
            .toSet();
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
      });

  Future<BrightspaceAccount> setImportFolders(
    BrightspaceImportFolders folders, {
    required int replaceEpoch,
  }) => _mutex.synchronized(() async {
    final stored = await _requiredConnection();
    final reconciled = folders.reconcileWithEpoch(replaceEpoch);
    final updated = _StoredConnection(
      account: stored.account.copyWith(importFolders: reconciled),
      credentials: stored.credentials,
      lpVersion: stored.lpVersion,
      leVersion: stored.leVersion,
    );
    await _write(updated);
    return updated.account;
  });

  Future<BrightspaceAccount?> updateImportFoldersIfUnchanged({
    required String origin,
    required String userId,
    required String connectionToken,
    required BrightspaceImportFolders expected,
    required BrightspaceImportFolders updated,
    required int replaceEpoch,
  }) => _mutex.synchronized(() async {
    final stored = await _read();
    if (stored == null ||
        !_matchesIdentity(
          stored.account,
          origin: origin,
          userId: userId,
          connectionToken: connectionToken,
        )) {
      return null;
    }
    final currentReconciled = stored.account.importFolders.reconcileWithEpoch(
      replaceEpoch,
    );
    final expectedReconciled = expected.reconcileWithEpoch(replaceEpoch);
    if (currentReconciled != expectedReconciled) {
      return null;
    }
    final nextFolders = updated.reconcileWithEpoch(replaceEpoch);
    final next = _StoredConnection(
      account: stored.account.copyWith(importFolders: nextFolders),
      credentials: stored.credentials,
      lpVersion: stored.lpVersion,
      leVersion: stored.leVersion,
    );
    await _write(next);
    return next.account;
  });

  Future<BrightspaceAccount?> resetBoundImportFolderIdsForReplace({
    required int preRestoreEpoch,
    required Map<int, String> liveFolderNames,
    required int newReplaceEpoch,
  }) => _mutex.synchronized(() async {
    final stored = await _read();
    if (stored == null) return null;
    final current = stored.account.importFolders;

    BrightspaceFolderDestination resetDestination(
      BrightspaceFolderDestination destination,
    ) {
      if (destination.target != BrightspaceFolderTargetKind.folder) {
        return destination;
      }
      if (current.replaceEpoch != preRestoreEpoch) {
        // Stored bindings were already out of sync with the pre-restore DB
        // (e.g., an earlier Replace restore failed to update secure storage).
        // Do not map reused IDs to unrelated folder names.
        return const BrightspaceFolderDestination.inbox();
      }
      final liveName = destination.folderId == null
          ? null
          : liveFolderNames[destination.folderId!]?.trim();
      if (liveName == null || liveName.isEmpty) {
        // Folder had already been deleted before Replace restore; keep it in Inbox.
        return const BrightspaceFolderDestination.inbox();
      }
      return BrightspaceFolderDestination.autoDefault(liveName);
    }

    final nextFolders = current.copyWith(
      assignments: resetDestination(current.assignments),
      quizzes: resetDestination(current.quizzes),
      replaceEpoch: newReplaceEpoch,
    );
    final updated = _StoredConnection(
      account: stored.account.copyWith(importFolders: nextFolders),
      credentials: stored.credentials,
      lpVersion: stored.lpVersion,
      leVersion: stored.leVersion,
    );
    await _write(updated);
    return updated.account;
  });

  Future<void> disconnect() => _mutex.synchronized(() async {
    try {
      await _storage.delete();
    } catch (_) {
      throw const BrightspaceException(BrightspaceFailure.storage);
    }
  });

  static bool _matchesConnection(
    _StoredConnection current,
    BrightspaceAccount expected,
  ) => _matchesIdentity(
    current.account,
    origin: expected.origin,
    userId: expected.userId,
    connectionToken: expected.connectionToken,
  );

  static bool _matchesIdentity(
    BrightspaceAccount account, {
    required String origin,
    required String userId,
    required String connectionToken,
  }) =>
      account.origin == origin &&
      account.userId == userId &&
      account.connectionToken == connectionToken;

  static String _generateConnectionToken() {
    final random = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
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
        importFolders: BrightspaceImportFolders.fromJson(data['importFolders']),
        connectionToken: data['connectionToken'] as String? ?? '',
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
          'importFolders': stored.account.importFolders.toJson(),
          'connectionToken': stored.account.connectionToken,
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
