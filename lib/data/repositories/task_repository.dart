import '../../domain/models/planner_task.dart';

abstract class TaskRepository {
  Stream<List<PlannerTask>> watchTasks();
  Future<PlannerTask?> getTask(int id);
  Future<int> createTask(TaskDraft draft);
}
