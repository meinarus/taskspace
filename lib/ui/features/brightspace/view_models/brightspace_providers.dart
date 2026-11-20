import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../domain/models/brightspace_account.dart';

final brightspaceAccountProvider =
    FutureProvider.autoDispose<BrightspaceAccount?>((ref) {
      return ref.watch(brightspaceRepositoryProvider).readAccount();
    });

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

  Future<bool> disconnect() => _run(() async {
    await ref.read(brightspaceBrowserSessionProvider).clear();
    await ref.read(brightspaceRepositoryProvider).disconnect();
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
