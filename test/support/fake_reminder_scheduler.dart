import 'package:taskspace/data/services/reminder_scheduler.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_task.dart';

class FakeReminderScheduler implements ReminderScheduler {
  final List<PlannerTask> syncedTasks = [];
  final List<int> cancelledTaskIds = [];
  final List<ClassScheduleEntry> syncedSchedules = [];
  final List<int> cancelledScheduleIds = [];
  int reconnectNotificationsShown = 0;
  int reconnectNotificationsCancelled = 0;
  int resyncCount = 0;
  int permissionRequests = 0;
  int openNotificationSettingsCount = 0;
  bool notificationsEnabled = true;
  bool? permissionRequestResult = true;

  @override
  Future<bool?> requestPermission() async {
    permissionRequests++;
    return permissionRequestResult;
  }

  @override
  Future<bool> areNotificationsEnabled() async => notificationsEnabled;

  @override
  Future<void> openNotificationSettings() async {
    openNotificationSettingsCount++;
  }

  @override
  Future<void> syncTaskReminder(PlannerTask task) async {
    syncedTasks.add(task);
  }

  @override
  Future<void> cancelTaskReminder(int taskId) async {
    cancelledTaskIds.add(taskId);
  }

  @override
  Future<void> syncScheduleReminder(ClassScheduleEntry entry) async {
    syncedSchedules.add(entry);
  }

  @override
  Future<void> cancelScheduleReminder(int scheduleId) async {
    cancelledScheduleIds.add(scheduleId);
  }

  @override
  Future<void> showBrightspaceReconnectNotification() async {
    reconnectNotificationsShown++;
  }

  @override
  Future<void> cancelBrightspaceReconnectNotification() async {
    reconnectNotificationsCancelled++;
  }

  @override
  Future<void> resyncAll({
    required List<PlannerTask> tasks,
    required List<ClassScheduleEntry> schedules,
  }) async {
    resyncCount++;
  }
}
