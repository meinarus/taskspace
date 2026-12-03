import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../data/services/brightspace_background_sync.dart';
import '../../../../domain/models/brightspace_account.dart';
import '../../../../domain/models/brightspace_coursework.dart';
import '../../../../domain/models/task_organization.dart';
import '../../tasks/view_models/task_providers.dart';

final brightspaceAccountProvider =
    FutureProvider.autoDispose<BrightspaceAccount?>((ref) {
      return ref.watch(brightspaceRepositoryProvider).readAccount();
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

final brightspaceActionsProvider =
    NotifierProvider<BrightspaceActions, AsyncValue<void>>(
      BrightspaceActions.new,
    );

class BrightspaceActions extends Notifier<AsyncValue<void>> {
  static const autoSyncInterval = Duration(minutes: 15);

  bool _autoSyncInFlight = false;

  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<bool> finishLogin(String origin) => _run(() async {
    final credentials = await ref
        .read(brightspaceBrowserSessionProvider)
        .readCredentials(origin);
    final account = await ref
        .read(brightspaceRepositoryProvider)
        .connect(origin, credentials);
    await _ensureSelectedCourseSubjects(account);
    await _configureScheduler(account);
  });

  Future<bool> refresh() => _run(() async {
    final account = await ref
        .read(brightspaceRepositoryProvider)
        .refreshCourses();
    await _ensureSelectedCourseSubjects(account);
    await _configureScheduler(account);
  });

  Future<bool> saveSelection(Set<String> ids) => _run(() async {
    final account = await ref
        .read(brightspaceRepositoryProvider)
        .saveSelection(ids);
    await _ensureSelectedCourseSubjects(account);
    await _configureScheduler(account);
  });

  Future<bool> setAutoSyncEnabled(bool enabled) => _run(() async {
    final account = await ref
        .read(brightspaceRepositoryProvider)
        .setAutoSyncEnabled(enabled);
    await _configureScheduler(account);
    if (enabled &&
        !account.needsReconnect &&
        account.selectedCourseIds.isNotEmpty) {
      unawaited(autoSync());
    }
  });

  Future<BrightspaceSyncSummary?> syncCoursework() async {
    BrightspaceSyncSummary? summary;
    final ok = await _run(() async {
      ref.read(brightspaceSyncSummaryProvider.notifier).setSummary(null);
      final outcome = await runBrightspaceCourseworkSync(
        brightspace: ref.read(brightspaceRepositoryProvider),
        tasks: ref.read(taskRepositoryProvider),
        reminders: ref.read(reminderSchedulerProvider),
        organization: ref.read(organizationRepositoryProvider),
      );
      summary = outcome.summary;
      if (ref.mounted && summary != null) {
        ref.read(brightspaceSyncSummaryProvider.notifier).setSummary(summary);
        ref.invalidate(taskProvider);
      }
    });
    return ok ? summary : null;
  }

  Future<BrightspaceSyncSummary?> autoSync({bool force = false}) async {
    if (state.isLoading || _autoSyncInFlight) return null;
    _autoSyncInFlight = true;
    try {
      final brightspace = ref.read(brightspaceRepositoryProvider);
      final account = await brightspace.readAccount();
      if (account == null) return null;
      await _configureScheduler(account);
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
        requireAutoSyncEnabled: true,
        minInterval: force ? null : autoSyncInterval,
      );
      if (ref.mounted && outcome.summary != null) {
        ref
            .read(brightspaceSyncSummaryProvider.notifier)
            .setSummary(outcome.summary);
        ref.invalidate(brightspaceAccountProvider);
        ref.invalidate(taskProvider);
      }
      return outcome.summary;
    } on BrightspaceException catch (error) {
      if (ref.mounted && error.kind == BrightspaceFailure.expired) {
        ref.invalidate(brightspaceAccountProvider);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      _autoSyncInFlight = false;
    }
  }

  Future<bool> disconnect() => _run(() async {
    await ref.read(brightspaceSyncSchedulerProvider).cancel();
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

  Future<void> _configureScheduler(BrightspaceAccount account) => ref
      .read(brightspaceSyncSchedulerProvider)
      .configure(
        enabled: account.autoSyncEnabled && !account.needsReconnect,
        hasCourses: account.selectedCourseIds.isNotEmpty,
      );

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
