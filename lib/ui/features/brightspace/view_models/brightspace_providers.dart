import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../domain/models/brightspace_account.dart';
import '../../../../domain/models/brightspace_coursework.dart';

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
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<bool> finishLogin(String origin) => _run(() async {
    final credentials = await ref
        .read(brightspaceBrowserSessionProvider)
        .readCredentials(origin);
    await ref.read(brightspaceRepositoryProvider).connect(origin, credentials);
  });

  Future<bool> refresh() => _run(() async {
    await ref.read(brightspaceRepositoryProvider).refreshCourses();
  });

  Future<bool> saveSelection(Set<String> ids) => _run(() async {
    await ref.read(brightspaceRepositoryProvider).saveSelection(ids);
  });

  Future<BrightspaceSyncSummary?> syncCoursework() async {
    BrightspaceSyncSummary? summary;
    final ok = await _run(() async {
      ref.read(brightspaceSyncSummaryProvider.notifier).setSummary(null);
      final brightspace = ref.read(brightspaceRepositoryProvider);
      final account = await brightspace.readAccount();
      if (account == null) {
        throw const BrightspaceException(BrightspaceFailure.expired);
      }
      if (account.selectedCourseIds.isEmpty) return;
      final fetched = await brightspace.fetchSelectedCoursework();
      final now = DateTime.now();
      final counts = await ref
          .read(taskRepositoryProvider)
          .syncBrightspaceCoursework(fetched.origin, fetched.items, now);
      await brightspace.recordSync(now);
      summary = BrightspaceSyncSummary(
        importedCount: counts.imported,
        updatedCount: counts.updated,
        unchangedCount: counts.unchanged,
        courseCount: account.selectedCourseIds.length,
        partialCourseCount: fetched.partialCourseIds.length,
        syncedAt: now,
      );
      if (ref.mounted) {
        ref.read(brightspaceSyncSummaryProvider.notifier).setSummary(summary);
      }
    });
    return ok ? summary : null;
  }

  Future<bool> disconnect() => _run(() async {
    await ref.read(brightspaceBrowserSessionProvider).clear();
    await ref.read(brightspaceRepositoryProvider).disconnect();
    if (ref.mounted) {
      ref.read(brightspaceSyncSummaryProvider.notifier).setSummary(null);
    }
  });

  void clearError() {
    if (!state.isLoading) state = const AsyncData(null);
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
