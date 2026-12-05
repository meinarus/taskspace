import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../domain/models/class_schedule.dart';
import '../../domain/models/planner_task.dart';
import '../../domain/models/reminder.dart';

abstract class ReminderScheduler {
  Future<bool?> requestPermission();
  Future<bool> areNotificationsEnabled();
  Future<void> openNotificationSettings();
  Future<void> syncTaskReminder(PlannerTask task, {int? defaultMinutesBefore});
  Future<void> cancelTaskReminder(int taskId);
  Future<void> syncScheduleReminder(
    ClassScheduleEntry entry, {
    int? defaultMinutesBefore,
  });
  Future<void> cancelScheduleReminder(int scheduleId);
  Future<void> showBrightspaceReconnectNotification();
  Future<void> cancelBrightspaceReconnectNotification();
  Future<void> resyncAll({
    required List<PlannerTask> tasks,
    required List<ClassScheduleEntry> schedules,
    bool taskRemindersEnabled = true,
    bool classRemindersEnabled = true,
    int? defaultTaskMinutes,
    int? defaultClassMinutes,
    bool cancelUnscheduled = true,
  });
}

const int brightspaceReconnectNotificationId = 0x7FFFFFF0;

int taskNotificationId(int taskId) => (taskId & 0x1FFFFFFF) * 2;

int scheduleNotificationId(int scheduleId) => (scheduleId & 0x1FFFFFFF) * 2 + 1;

int taskDeadlineNotificationId(int taskId) =>
    0x40000000 | (taskId & 0x1FFFFFFF);

DateTime? computeTaskReminderTime(
  PlannerTask task,
  DateTime now, {
  int? defaultMinutesBefore,
}) {
  final dueAt = task.dueAt;
  final minutesBefore = resolveEffectiveTaskReminderMinutes(
    task.reminderMinutesBefore,
    defaultMinutesBefore,
  );
  if (task.isCompleted || dueAt == null || minutesBefore == null) {
    return null;
  }
  final remindAt = dueAt.subtract(Duration(minutes: minutesBefore));
  return remindAt.isAfter(now) ? remindAt : null;
}

DateTime? computeTaskDeadlineReminderTime(
  PlannerTask task,
  DateTime now, {
  int? defaultMinutesBefore,
}) {
  if (task.isCompleted) return null;
  final dueAt = task.dueAt;
  if (dueAt == null || !dueAt.isAfter(now)) return null;
  final effectiveMinutes = resolveEffectiveTaskReminderMinutes(
    task.reminderMinutesBefore,
    defaultMinutesBefore,
  );
  if (effectiveMinutes == null || effectiveMinutes <= 0) return null;
  return dueAt;
}

DateTime? computeNextClassReminderTime(
  ClassScheduleEntry entry,
  DateTime now, {
  int? defaultMinutesBefore,
}) {
  final minutesBefore = resolveEffectiveReminderMinutes(
    entry.reminderMinutesBefore,
    defaultMinutesBefore,
  );
  if (minutesBefore == null) return null;
  final todayStart = DateTime(now.year, now.month, now.day);
  final daysAhead = (entry.day.isoDay - now.weekday + 7) % 7;
  final classStart = todayStart.add(
    Duration(days: daysAhead, minutes: entry.startMinutes),
  );
  var remindAt = classStart.subtract(Duration(minutes: minutesBefore));
  while (!remindAt.isAfter(now)) {
    remindAt = remindAt.add(const Duration(days: 7));
  }
  return remindAt;
}

class LocalReminderScheduler implements ReminderScheduler {
  LocalReminderScheduler({
    FlutterLocalNotificationsPlugin? plugin,
    DateTime Function()? clock,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _clock = clock ?? DateTime.now;

  static const _taskChannelId = 'task_reminders';
  static const _taskChannelName = 'Task reminders';
  static const _taskChannelDescription =
      'Notifications for upcoming task deadlines';

  static const _classChannelId = 'class_reminders';
  static const _classChannelName = 'Class reminders';
  static const _classChannelDescription =
      'Weekly notifications before scheduled classes';

  static const _brightspaceChannelId = 'brightspace_alerts';
  static const _brightspaceChannelName = 'Brightspace alerts';
  static const _brightspaceChannelDescription =
      'Notifications when your Brightspace session expires';

  final FlutterLocalNotificationsPlugin _plugin;
  final DateTime Function() _clock;
  bool _initialized = false;
  late tz.Location _location;

  static bool get _isSupportedPlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  Future<bool> _ensureInitialized() async {
    if (!_isSupportedPlatform) return false;
    if (_initialized) return true;
    tz_data.initializeTimeZones();
    _location = _resolveLocalLocation(_clock());
    try {
      final initialized = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      if (initialized != true) return false;
      _initialized = true;
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } on Error {
      // Unregistered plugin instances in headless tests throw LateInitializationError.
      return false;
    }
  }

  Future<void> _runPlugin(Future<void> Function() action) async {
    try {
      await action();
    } on MissingPluginException {
      // Headless tests and unsupported hosts do not register the plugin.
    } on PlatformException {
      // Ignore transient platform channel errors so task/class saves succeed.
    } on Error {
      // Ignore UnimplementedError / unregistered plugin Errors in tests.
    }
  }

  static tz.Location _resolveLocalLocation(DateTime now) {
    final targetOffset = now.timeZoneOffset;
    final targetName = now.timeZoneName;
    for (final location in tz.timeZoneDatabase.locations.values) {
      final zone = location.currentTimeZone;
      if (zone.offset == targetOffset && zone.abbreviation == targetName) {
        return location;
      }
    }
    for (final location in tz.timeZoneDatabase.locations.values) {
      if (location.currentTimeZone.offset == targetOffset) {
        return location;
      }
    }
    return tz.UTC;
  }

  AndroidFlutterLocalNotificationsPlugin? get _androidPlugin {
    try {
      return _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } on Error {
      return null;
    }
  }

  @override
  Future<bool?> requestPermission() async {
    if (!_isSupportedPlatform) return null;
    final android = _androidPlugin;
    if (android == null) return null;
    try {
      return await android.requestNotificationsPermission();
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } on Error {
      return null;
    }
  }

  @override
  Future<bool> areNotificationsEnabled() async {
    if (!_isSupportedPlatform) return true;
    final android = _androidPlugin;
    if (android == null) return true;
    try {
      return (await android.areNotificationsEnabled()) ?? true;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return true;
    } on Error {
      return true;
    }
  }

  @override
  Future<void> openNotificationSettings() async {
    if (!_isSupportedPlatform) return;
    final android = _androidPlugin;
    if (android == null) return;
    await _runPlugin(android.openAppNotificationSettings);
  }

  Future<AndroidScheduleMode> _androidScheduleMode() async {
    final android = _androidPlugin;
    if (android == null) return AndroidScheduleMode.inexactAllowWhileIdle;
    final exactAllowed = await android.canScheduleExactNotifications();
    return exactAllowed == true
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  tz.TZDateTime _toTzDateTime(DateTime localTime) =>
      tz.TZDateTime.from(localTime.toUtc(), _location);

  @override
  Future<void> syncTaskReminder(
    PlannerTask task, {
    int? defaultMinutesBefore,
  }) async {
    final now = _clock();
    final effectiveMinutes = resolveEffectiveTaskReminderMinutes(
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
    if (remindAt == null && deadlineAt == null) {
      await cancelTaskReminder(task.id);
      return;
    }
    if (!await _ensureInitialized()) return;
    await _runPlugin(() async {
      final scheduleMode = await _androidScheduleMode();
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _taskChannelId,
          _taskChannelName,
          channelDescription: _taskChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
      );
      if (remindAt != null && effectiveMinutes != null) {
        await _plugin.zonedSchedule(
          id: taskNotificationId(task.id),
          title: task.title,
          body: formatReminderOffset(effectiveMinutes),
          scheduledDate: _toTzDateTime(remindAt),
          notificationDetails: details,
          androidScheduleMode: scheduleMode,
        );
      } else {
        await _plugin.cancel(id: taskNotificationId(task.id));
      }
      if (deadlineAt != null) {
        await _plugin.zonedSchedule(
          id: taskDeadlineNotificationId(task.id),
          title: task.title,
          body: formatReminderOffset(0),
          scheduledDate: _toTzDateTime(deadlineAt),
          notificationDetails: details,
          androidScheduleMode: scheduleMode,
        );
      } else {
        await _plugin.cancel(id: taskDeadlineNotificationId(task.id));
      }
    });
  }

  @override
  Future<void> cancelTaskReminder(int taskId) async {
    if (!await _ensureInitialized()) return;
    await _runPlugin(() async {
      await _plugin.cancel(id: taskNotificationId(taskId));
      await _plugin.cancel(id: taskDeadlineNotificationId(taskId));
    });
  }

  @override
  Future<void> syncScheduleReminder(
    ClassScheduleEntry entry, {
    int? defaultMinutesBefore,
  }) async {
    final effectiveMinutes = resolveEffectiveReminderMinutes(
      entry.reminderMinutesBefore,
      defaultMinutesBefore,
    );
    final remindAt = computeNextClassReminderTime(
      entry,
      _clock(),
      defaultMinutesBefore: defaultMinutesBefore,
    );
    if (remindAt == null || effectiveMinutes == null) {
      await cancelScheduleReminder(entry.id);
      return;
    }
    if (!await _ensureInitialized()) return;
    await _runPlugin(() async {
      final scheduleMode = await _androidScheduleMode();
      final offsetText = formatReminderOffset(
        effectiveMinutes,
        atZeroLabel: 'At class time',
      );
      final body = entry.location.isEmpty
          ? offsetText
          : '$offsetText · ${entry.location}';
      await _plugin.zonedSchedule(
        id: scheduleNotificationId(entry.id),
        title: entry.subjectName,
        body: body,
        scheduledDate: _toTzDateTime(remindAt),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _classChannelId,
            _classChannelName,
            channelDescription: _classChannelDescription,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: scheduleMode,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    });
  }

  @override
  Future<void> cancelScheduleReminder(int scheduleId) async {
    if (!await _ensureInitialized()) return;
    await _runPlugin(
      () => _plugin.cancel(id: scheduleNotificationId(scheduleId)),
    );
  }

  @override
  Future<void> showBrightspaceReconnectNotification() async {
    if (!await _ensureInitialized()) return;
    await _runPlugin(
      () => _plugin.show(
        id: brightspaceReconnectNotificationId,
        title: 'Brightspace session expired',
        body: 'Open Taskspace to reconnect and resume coursework sync.',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _brightspaceChannelId,
            _brightspaceChannelName,
            channelDescription: _brightspaceChannelDescription,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
      ),
    );
  }

  @override
  Future<void> cancelBrightspaceReconnectNotification() async {
    if (!await _ensureInitialized()) return;
    await _runPlugin(
      () => _plugin.cancel(id: brightspaceReconnectNotificationId),
    );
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
    final now = _clock();
    for (final task in tasks) {
      if (!taskRemindersEnabled) {
        if (cancelUnscheduled) {
          await cancelTaskReminder(task.id);
        }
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
      } else if (cancelUnscheduled) {
        await cancelTaskReminder(task.id);
      }
    }
    for (final entry in schedules) {
      if (!classRemindersEnabled) {
        if (cancelUnscheduled) {
          await cancelScheduleReminder(entry.id);
        }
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
