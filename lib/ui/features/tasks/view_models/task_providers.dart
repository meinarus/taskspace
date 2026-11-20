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
      final id = await ref.read(taskRepositoryProvider).createTask(draft);
      if (ref.mounted) state = const AsyncData(null);
      return id;
    } catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<bool> updateTask(int id, TaskDraft draft) =>
      _changeTask(id, (repository) => repository.updateTask(id, draft));

  Future<bool> deleteTask(int id) =>
      _changeTask(id, (repository) => repository.deleteTask(id));

  Future<bool> setCompleted(int id, bool completed) =>
      _changeTask(id, (repository) => repository.setCompleted(id, completed));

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
