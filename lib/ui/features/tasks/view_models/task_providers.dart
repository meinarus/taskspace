import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../data/repositories/task_repository.dart';
import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/task_organization.dart';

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

final taskActionsProvider = NotifierProvider<TaskActions, AsyncValue<void>>(
  TaskActions.new,
);

class TaskActions extends Notifier<AsyncValue<void>> {
  int _activeOperations = 0;

  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<int?> createTask(TaskDraft draft) async {
    _beginOperation();
    try {
      final repository = ref.read(taskRepositoryProvider);
      final id = await repository.createTask(draft);
      await _reconcileTaskReminderSafely(id);
      _endOperation();
      return id;
    } catch (error, stackTrace) {
      _failOperation(error, stackTrace);
      return null;
    }
  }

  Future<bool> updateTask(int id, TaskDraft draft) =>
      _changeTask(id, (repository) async {
        await repository.updateTask(id, draft);
        await _reconcileTaskReminderSafely(id);
      });

  Future<bool> deleteTask(int id) => _changeTask(id, (repository) async {
    await repository.deleteTask(id);
    try {
      await ref.read(remindersMutexProvider).synchronized(() async {
        await ref.read(reminderSchedulerProvider).cancelTaskReminder(id);
      });
    } catch (_) {
      // Reminder cancellation errors must not report a committed delete as failed.
    }
  });

  Future<bool> setCompleted(int id, bool completed) =>
      _changeTask(id, (repository) async {
        final nextId = await repository.setCompleted(id, completed);
        await _reconcileTaskReminderSafely(id);
        if (nextId != null) {
          await _reconcileTaskReminderSafely(nextId);
        }
      });

  Future<void> _reconcileTaskReminderSafely(int taskId) async {
    try {
      await _reconcileTaskReminder(taskId);
    } catch (_) {
      // Reminder reconciliation errors must not report a committed write as failed.
    }
  }

  Future<void> _reconcileTaskReminder(int taskId) async {
    final mutex = ref.read(remindersMutexProvider);
    final repository = ref.read(taskRepositoryProvider);
    final prefsRepo = ref.read(preferencesRepositoryProvider);
    final scheduler = ref.read(reminderSchedulerProvider);
    await mutex.synchronized(() async {
      final prefs = await prefsRepo.load(forceRefresh: true);
      final freshTask = await repository.getTask(taskId);
      if (freshTask == null || !prefs.taskRemindersEnabled) {
        await scheduler.cancelTaskReminder(taskId);
      } else {
        await scheduler.syncTaskReminder(
          freshTask,
          defaultMinutesBefore: prefs.defaultTaskReminderMinutes,
        );
      }
    });
  }

  Future<bool> _changeTask(
    int id,
    Future<void> Function(TaskRepository) operation,
  ) async {
    _beginOperation();
    try {
      await operation(ref.read(taskRepositoryProvider));
      if (ref.mounted) {
        ref.invalidate(taskProvider(id));
      }
      _endOperation();
      return true;
    } catch (error, stackTrace) {
      _failOperation(error, stackTrace);
      return false;
    }
  }

  void _beginOperation() {
    _activeOperations++;
    if (ref.mounted) state = const AsyncLoading();
  }

  void _endOperation() {
    if (_activeOperations > 0) _activeOperations--;
    if (ref.mounted && _activeOperations == 0) {
      state = const AsyncData(null);
    }
  }

  void _failOperation(Object error, StackTrace stackTrace) {
    if (_activeOperations > 0) _activeOperations--;
    if (ref.mounted && _activeOperations == 0) {
      state = AsyncError(error, stackTrace);
    }
  }
}
