import '../../domain/models/brightspace_account.dart';
import '../../domain/models/brightspace_coursework.dart';
import '../../domain/models/planner_task.dart';

typedef BrightspaceCourseworkChanges = ({
  int imported,
  int updated,
  int unchanged,
  List<int> completedTaskIds,
  List<int> activeSyncedTaskIds,
  List<int> cancelledReminderTaskIds,
  BrightspaceImportFolders? resolvedImportFolders,
});

abstract class TaskRepository {
  Stream<List<PlannerTask>> watchTasks();
  Future<List<PlannerTask>> listTasks();
  Future<PlannerTask?> getTask(int id);
  Future<int> createTask(TaskDraft draft);
  Future<void> updateTask(int id, TaskDraft draft);
  Future<void> deleteTask(int id);

  /// Returns the next occurrence's ID if completing the task creates one.
  Future<int?> setCompleted(int id, bool completed);
  Future<int> getBrightspaceReplaceEpoch();
  Future<BrightspaceCourseworkChanges> syncBrightspaceCoursework(
    String origin,
    List<BrightspaceCourseworkItem> items,
    DateTime syncedAt, {
    BrightspaceImportFolders? importFolders,
    int? defaultTaskReminderMinutes,
  });
}
