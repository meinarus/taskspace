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
      final repository = ref.read(scheduleRepositoryProvider);
      final ids = await repository.createSchedules(drafts);
      await _reconcileScheduleReminders(ids);
      if (ref.mounted) state = const AsyncData(null);
      return ids;
    } catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<bool> updateSchedule(int id, ClassScheduleDraft draft) =>
      _changeSchedule(id, (repo) async {
        await repo.updateSchedule(id, draft);
        await _reconcileScheduleReminders([id]);
      });

  Future<bool> deleteSchedule(int id) => _changeSchedule(id, (repo) async {
    await repo.deleteSchedule(id);
    await ref.read(remindersMutexProvider).synchronized(() async {
      await ref.read(reminderSchedulerProvider).cancelScheduleReminder(id);
    });
  });

  Future<void> _reconcileScheduleReminders(List<int> ids) async {
    if (ids.isEmpty) return;
    final mutex = ref.read(remindersMutexProvider);
    final repository = ref.read(scheduleRepositoryProvider);
    final prefsRepo = ref.read(preferencesRepositoryProvider);
    final scheduler = ref.read(reminderSchedulerProvider);
    await mutex.synchronized(() async {
      final prefs = await prefsRepo.load(forceRefresh: true);
      for (final id in ids) {
        final fresh = await repository.getSchedule(id);
        if (fresh == null || !prefs.classRemindersEnabled) {
          await scheduler.cancelScheduleReminder(id);
        } else {
          await scheduler.syncScheduleReminder(
            fresh,
            defaultMinutesBefore: prefs.defaultClassReminderMinutes,
          );
        }
      }
    });
  }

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
