import '../../domain/models/brightspace_coursework.dart';
import '../../domain/models/planner_task.dart';

abstract class TaskRepository {
  Stream<List<PlannerTask>> watchTasks();
  Future<PlannerTask?> getTask(int id);
  Future<int> createTask(TaskDraft draft);
  Future<void> updateTask(int id, TaskDraft draft);
  Future<void> deleteTask(int id);

  /// Returns the next occurrence's ID if completing the task creates one.
  Future<int?> setCompleted(int id, bool completed);
  Future<({int imported, int updated, int unchanged})>
  syncBrightspaceCoursework(
    String origin,
    List<BrightspaceCourseworkItem> items,
    DateTime syncedAt,
  );
}
