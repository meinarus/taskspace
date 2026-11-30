import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../data/repositories/task_repository.dart';
import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/task_organization.dart';
import '../../settings/view_models/settings_providers.dart';

final tasksProvider = StreamProvider.autoDispose<List<PlannerTask>>((ref) {
  return ref.watch(taskRepositoryProvider).watchTasks();
});

final organizedTasksProvider = Provider.autoDispose
    .family<AsyncValue<List<PlannerTask>>, (OrganizationKind, int)>((
      ref,
      selection,
    ) {
      return ref
          .watch(tasksProvider)
          .whenData(
            (tasks) => tasks
                .where(
                  (task) => switch (selection.$1) {
                    OrganizationKind.subject => task.subjectId == selection.$2,
                    OrganizationKind.folder => task.folderId == selection.$2,
                    OrganizationKind.label => task.labelIds.contains(
                      selection.$2,
                    ),
                  },
                )
                .toList(),
          );
    });

final taskProvider = FutureProvider.autoDispose.family<PlannerTask?, int>((
  ref,
  id,
) {
  return ref.watch(taskRepositoryProvider).getTask(id);
});

final taskActionsProvider =
    NotifierProvider.autoDispose<TaskActions, AsyncValue<void>>(
      TaskActions.new,
    );

class TaskActions extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<int?> createTask(TaskDraft draft) async {
    state = const AsyncLoading();
    try {
      final repository = ref.read(taskRepositoryProvider);
      final id = await repository.createTask(draft);
      final created = await repository.getTask(id);
      if (created != null) {
        await _syncReminderIfEnabled(created);
      }
      if (ref.mounted) state = const AsyncData(null);
      return id;
    } catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<bool> updateTask(int id, TaskDraft draft) =>
      _changeTask(id, (repository) async {
        await repository.updateTask(id, draft);
        final updated = await repository.getTask(id);
        if (updated != null) {
          await _syncReminderIfEnabled(updated);
        }
      });

  Future<bool> deleteTask(int id) => _changeTask(id, (repository) async {
    await repository.deleteTask(id);
    await ref.read(reminderSchedulerProvider).cancelTaskReminder(id);
  });

  Future<bool> setCompleted(int id, bool completed) =>
      _changeTask(id, (repository) async {
        final nextId = await repository.setCompleted(id, completed);
        final updated = await repository.getTask(id);
        if (updated != null) {
          await _syncReminderIfEnabled(updated);
        }
        if (nextId != null) {
          final next = await repository.getTask(nextId);
          if (next != null) await _syncReminderIfEnabled(next);
        }
      });

  Future<void> _syncReminderIfEnabled(PlannerTask task) async {
    final scheduler = ref.read(reminderSchedulerProvider);
    if (ref.read(appPreferencesProvider).taskRemindersEnabled) {
      await scheduler.syncTaskReminder(task);
    } else {
      await scheduler.cancelTaskReminder(task.id);
    }
  }

  Future<bool> _changeTask(
    int id,
    Future<void> Function(TaskRepository) operation,
  ) async {
    state = const AsyncLoading();
    try {
      await operation(ref.read(taskRepositoryProvider));
      if (ref.mounted) {
        ref.invalidate(taskProvider(id));
        state = const AsyncData(null);
      }
      return true;
    } catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return false;
    }
  }
}
