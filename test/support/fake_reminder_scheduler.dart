import 'package:taskspace/data/services/reminder_scheduler.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/reminder.dart';

class FakeReminderScheduler implements ReminderScheduler {
  FakeReminderScheduler({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final List<PlannerTask> syncedTasks = [];
  final List<int> cancelledTaskIds = [];
  final List<ClassScheduleEntry> syncedSchedules = [];
  final List<int> cancelledScheduleIds = [];
  final Map<int, int> activeTaskOffsets = {};
  final Set<int> activeTaskDeadlineIds = {};
  final Map<int, int> activeScheduleOffsets = {};
  int reconnectNotificationsShown = 0;
  int reconnectNotificationsCancelled = 0;
  int resyncCount = 0;
  int permissionRequests = 0;
  int openNotificationSettingsCount = 0;
  bool notificationsEnabled = true;
  bool exactAlarmsAllowed = true;
  bool? permissionRequestResult = true;

  @override
  Future<bool?> requestPermission() async {
    permissionRequests++;
    return permissionRequestResult;
  }

  @override
  Future<bool> areNotificationsEnabled() async => notificationsEnabled;

  @override
  Future<bool> canScheduleExactAlarms() async => exactAlarmsAllowed;

  @override
  Future<void> openNotificationSettings() async {
    openNotificationSettingsCount++;
  }

  @override
  Future<void> syncTaskReminder(
    PlannerTask task, {
    int? defaultMinutesBefore,
  }) async {
    syncedTasks.add(task);
    final now = _clock();
    final effective = resolveEffectiveTaskReminderMinutes(
      task.reminderMinutesBefore,
      defaultMinutesBefore,
    );
    final remindAt = computeTaskReminderTime(
      task,
      now,
      defaultMinutesBefore: defaultMinutesBefore,
    );
    final deadlineAt = computeTaskDeadlineReminderTime(
      task,
      now,
      defaultMinutesBefore: defaultMinutesBefore,
    );
    if (effective == null || remindAt == null) {
      activeTaskOffsets.remove(task.id);
    } else {
      activeTaskOffsets[task.id] = effective;
    }
    if (deadlineAt == null) {
      activeTaskDeadlineIds.remove(task.id);
    } else {
      activeTaskDeadlineIds.add(task.id);
    }
  }

  @override
  Future<void> cancelTaskReminder(int taskId) async {
    cancelledTaskIds.add(taskId);
    activeTaskOffsets.remove(taskId);
    activeTaskDeadlineIds.remove(taskId);
  }

  @override
  Future<void> syncScheduleReminder(
    ClassScheduleEntry entry, {
    int? defaultMinutesBefore,
  }) async {
    syncedSchedules.add(entry);
    final effective = resolveEffectiveReminderMinutes(
      entry.reminderMinutesBefore,
      defaultMinutesBefore,
    );
    final remindAt = computeNextClassReminderTime(
      entry,
      _clock(),
      defaultMinutesBefore: defaultMinutesBefore,
    );
    if (effective == null || remindAt == null) {
      activeScheduleOffsets.remove(entry.id);
    } else {
      activeScheduleOffsets[entry.id] = effective;
    }
  }

  @override
  Future<void> cancelScheduleReminder(int scheduleId) async {
    cancelledScheduleIds.add(scheduleId);
    activeScheduleOffsets.remove(scheduleId);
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
    bool taskRemindersEnabled = true,
    bool classRemindersEnabled = true,
    int? defaultTaskMinutes,
    int? defaultClassMinutes,
    bool cancelUnscheduled = true,
  }) async {
    resyncCount++;
    final now = _clock();
    for (final task in tasks) {
      if (!taskRemindersEnabled) {
        await cancelTaskReminder(task.id);
        continue;
      }
      final remindAt = computeTaskReminderTime(
        task,
        now,
        defaultMinutesBefore: defaultTaskMinutes,
      );
      final deadlineAt = computeTaskDeadlineReminderTime(
        task,
        now,
        defaultMinutesBefore: defaultTaskMinutes,
      );
      if (remindAt != null || deadlineAt != null) {
        await syncTaskReminder(task, defaultMinutesBefore: defaultTaskMinutes);
      } else if (cancelUnscheduled ||
          task.isCompleted ||
          task.dueAt == null ||
          task.reminderMinutesBefore == reminderMutedSentinel) {
        await cancelTaskReminder(task.id);
      }
    }
    for (final entry in schedules) {
      if (!classRemindersEnabled) {
        await cancelScheduleReminder(entry.id);
        continue;
      }
      final remindAt = computeNextClassReminderTime(
        entry,
        now,
        defaultMinutesBefore: defaultClassMinutes,
      );
      if (remindAt != null) {
        await syncScheduleReminder(
          entry,
          defaultMinutesBefore: defaultClassMinutes,
        );
      } else if (cancelUnscheduled) {
        await cancelScheduleReminder(entry.id);
      }
    }
  }
}
