import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../data/services/brightspace_background_sync.dart';
import '../../../../domain/models/brightspace_account.dart';
import '../../../../domain/models/brightspace_coursework.dart';
import '../../../../domain/models/task_organization.dart';
import '../../organization/view_models/organization_providers.dart';
import '../../tasks/view_models/task_providers.dart';

final brightspaceAccountProvider =
    FutureProvider.autoDispose<BrightspaceAccount?>((ref) {
      return ref.watch(brightspaceRepositoryProvider).readAccount();
    });

final brightspaceReplaceEpochProvider = FutureProvider.autoDispose<int>((ref) {
  return ref.watch(taskRepositoryProvider).getBrightspaceReplaceEpoch();
});

final brightspaceSyncSummaryProvider =
    NotifierProvider<BrightspaceSyncSummaryNotifier, BrightspaceSyncSummary?>(
      BrightspaceSyncSummaryNotifier.new,
    );

class BrightspaceSyncSummaryNotifier extends Notifier<BrightspaceSyncSummary?> {
  @override
  BrightspaceSyncSummary? build() => null;

  void setSummary(BrightspaceSyncSummary? summary) => state = summary;
}

final brightspaceAutoSyncingProvider =
    NotifierProvider<BrightspaceAutoSyncingNotifier, bool>(
      BrightspaceAutoSyncingNotifier.new,
    );

class BrightspaceAutoSyncingNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setSyncing(bool value) => state = value;
}

final brightspaceActionsProvider =
    NotifierProvider<BrightspaceActions, AsyncValue<void>>(
      BrightspaceActions.new,
    );

class BrightspaceActions extends Notifier<AsyncValue<void>> {
  static const autoSyncInterval = Duration(minutes: 2);

  Future<BrightspaceSyncSummary?>? _inFlightAutoSync;
  bool _inFlightAutoSyncForced = false;

  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<bool> finishLogin(String origin) async {
    BrightspaceAccount? connected;
    final ok = await _run(() async {
      final credentials = await ref
          .read(brightspaceBrowserSessionProvider)
          .readCredentials(origin);
      final brightspace = ref.read(brightspaceRepositoryProvider);
      final account = await brightspace.connect(origin, credentials);
      connected = account;
      await _ensureSelectedCourseSubjects(account);
      await brightspace.mutex.synchronized(() async {
        final current = await brightspace.readAccount();
        if (current != null &&
            current.connectionToken == account.connectionToken) {
          await _configureSchedulerSafely(current);
          await ref
              .read(reminderSchedulerProvider)
              .cancelBrightspaceReconnectNotification();
        }
      });
    });
    final account = connected;
    if (ok &&
        ref.mounted &&
        account != null &&
        account.autoSyncEnabled &&
        !account.needsReconnect &&
        account.selectedCourseIds.isNotEmpty) {
      unawaited(autoSync(force: true));
    }
    return ok;
  }

  Future<bool> refresh() => _run(() async {
    final account = await ref
        .read(brightspaceRepositoryProvider)
        .refreshCourses();
    await _ensureSelectedCourseSubjects(account);
    await _configureSchedulerSafely(account);
  });

  Future<bool> saveSelection(Set<String> ids) => _run(() async {
    final account = await ref
        .read(brightspaceRepositoryProvider)
        .saveSelection(ids);
    await _ensureSelectedCourseSubjects(account);
    await _configureSchedulerSafely(account);
  });

  Future<bool> setAutoSyncEnabled(bool enabled) async {
    BrightspaceAccount? updated;
    final ok = await _run(() async {
      final account = await ref
          .read(brightspaceRepositoryProvider)
          .setAutoSyncEnabled(enabled);
      updated = account;
      await _configureSchedulerSafely(account);
    });
    final account = updated;
    if (ok &&
        ref.mounted &&
        enabled &&
        account != null &&
        !account.needsReconnect &&
        account.selectedCourseIds.isNotEmpty) {
      unawaited(autoSync());
    }
    return ok;
  }

  Future<bool> updateImportFolders(BrightspaceImportFolders folders) =>
      _run(() async {
        final dbReplaceEpoch = await ref
            .read(taskRepositoryProvider)
            .getBrightspaceReplaceEpoch();
        await ref
            .read(brightspaceRepositoryProvider)
            .setImportFolders(folders, replaceEpoch: dbReplaceEpoch);
      });

  /// Creates (or selects a case-insensitive existing match) a folder for [kind]
  /// and saves it as the import destination. Returns `null` on success, or a
  /// user-facing validation/error message.
  Future<String?> createAndSelectImportFolder(
    BrightspaceItemKind kind,
    String name,
  ) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return 'Enter a folder name.';
    }
    if (state.isLoading) {
      return 'Another Brightspace action is already in progress.';
    }
    state = const AsyncLoading();
    try {
      final orgRepo = ref.read(organizationRepositoryProvider);
      final catalog = await orgRepo.getCatalog();
      OrganizationItem? existing;
      final normalized = trimmed.toLowerCase();
      for (final folder in catalog.ofKind(OrganizationKind.folder)) {
        if (folder.name.trim().toLowerCase() == normalized) {
          existing = folder;
          break;
        }
      }

      final int folderId;
      final String folderName;
      if (existing != null) {
        folderId = existing.id;
        folderName = existing.name;
      } else {
        try {
          folderId = await orgRepo.create(OrganizationKind.folder, trimmed);
          folderName = trimmed;
        } on OrganizationException catch (error) {
          if (ref.mounted) state = const AsyncData(null);
          return error.message;
        }
      }

      final dbReplaceEpoch = await ref
          .read(taskRepositoryProvider)
          .getBrightspaceReplaceEpoch();
      final brightspace = ref.read(brightspaceRepositoryProvider);
      final account = await brightspace.readAccount();
      if (account == null) {
        if (ref.mounted) {
          ref.invalidate(brightspaceAccountProvider);
          state = const AsyncData(null);
        }
        return const BrightspaceException(BrightspaceFailure.expired).message;
      }
      final reconciled = account.importFolders.reconcileWithEpoch(
        dbReplaceEpoch,
      );
      final next = reconciled
          .copyWith(mode: BrightspaceImportFolderMode.byKind)
          .withDestination(
            kind,
            BrightspaceFolderDestination.folder(id: folderId, name: folderName),
          );
      await brightspace.setImportFolders(next, replaceEpoch: dbReplaceEpoch);
      if (ref.mounted) {
        ref.invalidate(organizationCatalogProvider);
        ref.invalidate(brightspaceAccountProvider);
        state = const AsyncData(null);
      }
      return null;
    } on OrganizationException catch (error) {
      if (ref.mounted) state = const AsyncData(null);
      return error.message;
    } on BrightspaceException catch (error) {
      if (ref.mounted) {
        ref.invalidate(brightspaceAccountProvider);
        state = const AsyncData(null);
      }
      return error.message;
    } catch (_) {
      if (ref.mounted) {
        ref.invalidate(brightspaceAccountProvider);
        state = const AsyncData(null);
      }
      return const BrightspaceException(BrightspaceFailure.storage).message;
    }
  }

  Future<BrightspaceSyncSummary?> syncCoursework() async {
    if (_inFlightAutoSync != null) {
      await _inFlightAutoSync;
      if (!ref.mounted) return null;
    }
    BrightspaceSyncSummary? summary;
    final ok = await _run(() async {
      ref.read(brightspaceSyncSummaryProvider.notifier).setSummary(null);
      final outcome = await runBrightspaceCourseworkSync(
        brightspace: ref.read(brightspaceRepositoryProvider),
        tasks: ref.read(taskRepositoryProvider),
        reminders: ref.read(reminderSchedulerProvider),
        organization: ref.read(organizationRepositoryProvider),
        syncScheduler: ref.read(brightspaceSyncSchedulerProvider),
        preferencesRepository: ref.read(preferencesRepositoryProvider),
        remindersMutex: ref.read(remindersMutexProvider),
      );
      summary = outcome.summary;
      if (ref.mounted && summary != null) {
        ref.read(brightspaceSyncSummaryProvider.notifier).setSummary(summary);
        ref.invalidate(tasksProvider);
        ref.invalidate(taskProvider);
        ref.invalidate(organizationCatalogProvider);
      }
    });
    return ok ? summary : null;
  }

  Future<BrightspaceSyncSummary?> autoSync({bool force = false}) async {
    if (state.isLoading) return null;
    final existing = _inFlightAutoSync;
    if (existing != null) {
      if (!force || _inFlightAutoSyncForced) return existing;
      await existing;
      if (!ref.mounted || state.isLoading) return null;
      final nextExisting = _inFlightAutoSync;
      if (nextExisting != null) return nextExisting;
    }
    final future = _runAutoSync(force: force);
    _inFlightAutoSync = future;
    _inFlightAutoSyncForced = force;
    try {
      return await future;
    } finally {
      if (identical(_inFlightAutoSync, future)) {
        _inFlightAutoSync = null;
        _inFlightAutoSyncForced = false;
      }
    }
  }

  Future<BrightspaceSyncSummary?> _runAutoSync({required bool force}) async {
    if (ref.mounted) {
      ref.read(brightspaceAutoSyncingProvider.notifier).setSyncing(true);
    }
    try {
      final brightspace = ref.read(brightspaceRepositoryProvider);
      final account = await brightspace.readAccount();
      if (account == null) return null;
      await _configureSchedulerSafely(account);
      if (!account.autoSyncEnabled ||
          account.needsReconnect ||
          account.selectedCourseIds.isEmpty) {
        return null;
      }
      final outcome = await runBrightspaceCourseworkSync(
        brightspace: brightspace,
        tasks: ref.read(taskRepositoryProvider),
        reminders: ref.read(reminderSchedulerProvider),
        organization: ref.read(organizationRepositoryProvider),
        syncScheduler: ref.read(brightspaceSyncSchedulerProvider),
        preferencesRepository: ref.read(preferencesRepositoryProvider),
        remindersMutex: ref.read(remindersMutexProvider),
        shouldNotifyReconnect: () async {
          if (!ref.mounted) return false;
          final prefs = await ref
              .read(preferencesRepositoryProvider)
              .load(forceRefresh: true);
          return ref.mounted && prefs.reconnectNotificationsEnabled;
        },
        requireAutoSyncEnabled: true,
        minInterval: force ? null : autoSyncInterval,
      );
      if (ref.mounted && outcome.summary != null) {
        ref
            .read(brightspaceSyncSummaryProvider.notifier)
            .setSummary(outcome.summary);
        ref.invalidate(brightspaceAccountProvider);
        ref.invalidate(tasksProvider);
        ref.invalidate(taskProvider);
        ref.invalidate(organizationCatalogProvider);
      }
      return outcome.summary;
    } on BrightspaceException catch (error) {
      if (error.kind == BrightspaceFailure.expired && ref.mounted) {
        ref.invalidate(brightspaceAccountProvider);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (ref.mounted) {
        ref.read(brightspaceAutoSyncingProvider.notifier).setSyncing(false);
      }
    }
  }

  Future<bool> disconnect() => _run(() async {
    await _cancelSchedulerSafely();
    await ref
        .read(reminderSchedulerProvider)
        .cancelBrightspaceReconnectNotification();
    await ref.read(brightspaceBrowserSessionProvider).clear();
    await ref.read(brightspaceRepositoryProvider).disconnect();
    if (ref.mounted) {
      ref.read(brightspaceSyncSummaryProvider.notifier).setSummary(null);
    }
  });

  void clearError() {
    if (!state.isLoading) state = const AsyncData(null);
  }

  Future<void> _ensureSelectedCourseSubjects(BrightspaceAccount account) {
    final names = account.selectedCourses.map((course) => course.name);
    if (names.isEmpty) return Future.value();
    return ref
        .read(organizationRepositoryProvider)
        .ensureItems(OrganizationKind.subject, names);
  }

  Future<void> _configureSchedulerSafely(BrightspaceAccount account) async {
    try {
      await ref
          .read(brightspaceSyncSchedulerProvider)
          .configure(
            enabled: account.autoSyncEnabled && !account.needsReconnect,
            hasCourses: account.selectedCourseIds.isNotEmpty,
          );
    } catch (_) {
      // Scheduler failures must not block foreground Brightspace actions or sync.
    }
  }

  Future<void> _cancelSchedulerSafely() async {
    try {
      await ref.read(brightspaceSyncSchedulerProvider).cancel();
    } catch (_) {
      // Ignore scheduler cancel failures.
    }
  }

  Future<bool> _run(Future<void> Function() operation) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    try {
      await operation();
      if (ref.mounted) {
        ref.invalidate(brightspaceAccountProvider);
        state = const AsyncData(null);
      }
      return true;
    } catch (error, stackTrace) {
      if (ref.mounted) {
        ref.invalidate(brightspaceAccountProvider);
        state = AsyncError(
          error is BrightspaceException
              ? error
              : const BrightspaceException(BrightspaceFailure.storage),
          stackTrace,
        );
      }
      return false;
    }
  }
}
