import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../domain/models/planner_task.dart';

final tasksProvider = StreamProvider.autoDispose<List<PlannerTask>>((ref) {
  return ref.watch(taskRepositoryProvider).watchTasks();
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
}
