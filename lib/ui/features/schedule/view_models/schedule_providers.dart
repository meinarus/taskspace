import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../data/repositories/schedule_repository.dart';
import '../../../../domain/models/class_schedule.dart';

final schedulesProvider = StreamProvider.autoDispose<List<ClassScheduleEntry>>((
  ref,
) {
  return ref.watch(scheduleRepositoryProvider).watchSchedules();
});

final scheduleProvider = FutureProvider.autoDispose
    .family<ClassScheduleEntry?, int>((ref, id) {
      return ref.watch(scheduleRepositoryProvider).getSchedule(id);
    });

final scheduleActionsProvider =
    NotifierProvider.autoDispose<ScheduleActions, AsyncValue<void>>(
      ScheduleActions.new,
    );

class ScheduleActions extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<List<int>?> createSchedules(List<ClassScheduleDraft> drafts) async {
    if (state.isLoading) return null;
    state = const AsyncLoading();
    try {
      final ids = await ref
          .read(scheduleRepositoryProvider)
          .createSchedules(drafts);
      if (ref.mounted) state = const AsyncData(null);
      return ids;
    } catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<bool> updateSchedule(int id, ClassScheduleDraft draft) =>
      _changeSchedule(id, (repo) => repo.updateSchedule(id, draft));

  Future<bool> deleteSchedule(int id) =>
      _changeSchedule(id, (repo) => repo.deleteSchedule(id));

  Future<bool> _changeSchedule(
    int id,
    Future<void> Function(ScheduleRepository) operation,
  ) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    try {
      await operation(ref.read(scheduleRepositoryProvider));
      if (ref.mounted) {
        ref.invalidate(scheduleProvider(id));
        state = const AsyncData(null);
      }
      return true;
    } catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return false;
    }
  }
}
