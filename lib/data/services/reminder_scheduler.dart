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
  Future<bool> canScheduleExactAlarms();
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
  final daysAhead = (entry.day.isoDay - now.weekday + 7) % 7;
  final classStart = DateTime(
    now.year,
    now.month,
    now.day + daysAhead,
    entry.startMinutes ~/ 60,
    entry.startMinutes % 60,
  );
  var remindAt = classStart.subtract(Duration(minutes: minutesBefore));
  while (!remindAt.isAfter(now)) {
    remindAt = DateTime(
      remindAt.year,
      remindAt.month,
      remindAt.day + 7,
      remindAt.hour,
      remindAt.minute,
    );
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

  static const _timezoneChannel = MethodChannel('taskspace/timezone');

  final FlutterLocalNotificationsPlugin _plugin;
  final DateTime Function() _clock;
  bool _initialized = false;
  tz.Location _location = tz.UTC;

  static bool get _isSupportedPlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  Future<String?> _readPlatformTimeZoneId() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      final id = await _timezoneChannel.invokeMethod<String>(
        'getLocalTimezone',
      );
      if (id == null || id.trim().isEmpty) return null;
      return id.trim();
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } on Error {
      return null;
    }
  }

  Future<bool> _ensureInitialized() async {
    if (!_isSupportedPlatform) return false;
    if (_initialized) return true;
    try {
      final initialized = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_taskspace'),
        ),
      );
      if (initialized != true) return false;
      tz_data.initializeTimeZones();
      final platformTzId = await _readPlatformTimeZoneId();
      _location = resolveLocalLocation(
        _clock(),
        platformTimeZoneId: platformTzId,
      );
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

  @visibleForTesting
  static tz.Location resolveLocalLocation(
    DateTime now, {
    String? platformTimeZoneId,
    Duration? offsetOverride,
    String? timeZoneNameOverride,
  }) {
    if (platformTimeZoneId != null &&
        tz.timeZoneDatabase.locations.containsKey(platformTimeZoneId)) {
      return tz.getLocation(platformTimeZoneId);
    }
    final targetOffset = offsetOverride ?? now.timeZoneOffset;
    final nowEpochMs = now.millisecondsSinceEpoch;
    if (targetOffset.inMinutes % 60 == 0) {
      final hours = targetOffset.inHours;
      if (hours == 0) return tz.UTC;
      // IANA Etc/GMT uses inverted POSIX sign: Etc/GMT-8 == UTC+08:00.
      final etcName = hours > 0 ? 'Etc/GMT-$hours' : 'Etc/GMT+${-hours}';
      if (tz.timeZoneDatabase.locations.containsKey(etcName)) {
        final candidate = tz.getLocation(etcName);
        if (candidate.timeZone(nowEpochMs).offset == targetOffset) {
          return candidate;
        }
      }
    }
    final targetName = timeZoneNameOverride ?? now.timeZoneName;
    for (final location in tz.timeZoneDatabase.locations.values) {
      if (location.name.startsWith('Antarctica/')) continue;
      final zone = location.timeZone(nowEpochMs);
      if (zone.offset == targetOffset && zone.abbreviation == targetName) {
        return location;
      }
    }
    for (final location in tz.timeZoneDatabase.locations.values) {
      if (location.name.startsWith('Antarctica/')) continue;
      if (location.timeZone(nowEpochMs).offset == targetOffset) {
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
  Future<bool> canScheduleExactAlarms() async {
    if (!_isSupportedPlatform) return true;
    final android = _androidPlugin;
    if (android == null) return true;
    try {
      return (await android.canScheduleExactNotifications()) ?? true;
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
    final exactAllowed = await canScheduleExactAlarms();
    return exactAllowed
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  Future<void> _scheduleWithFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode scheduleMode,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: notificationDetails,
        androidScheduleMode: scheduleMode,
        matchDateTimeComponents: matchDateTimeComponents,
      );
    } on PlatformException catch (error) {
      if (scheduleMode == AndroidScheduleMode.exactAllowWhileIdle &&
          error.code == 'exact_alarms_not_permitted') {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: scheduledDate,
          notificationDetails: notificationDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: matchDateTimeComponents,
        );
        return;
      }
      rethrow;
    }
  }

  tz.TZDateTime _toUtcTzDateTime(DateTime localTime) =>
      tz.TZDateTime.from(localTime.toUtc(), tz.UTC);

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
    await _runPlugin(() async {
      if (remindAt != null && effectiveMinutes != null) {
        await _scheduleWithFallback(
          id: taskNotificationId(task.id),
          title: task.title,
          body: formatReminderOffset(effectiveMinutes),
          scheduledDate: _toUtcTzDateTime(remindAt),
          notificationDetails: details,
          scheduleMode: scheduleMode,
        );
      } else {
        await _plugin.cancel(id: taskNotificationId(task.id));
      }
    });
    await _runPlugin(() async {
      if (deadlineAt != null) {
        await _scheduleWithFallback(
          id: taskDeadlineNotificationId(task.id),
          title: task.title,
          body: formatReminderOffset(0),
          scheduledDate: _toUtcTzDateTime(deadlineAt),
          notificationDetails: details,
          scheduleMode: scheduleMode,
        );
      } else {
        await _plugin.cancel(id: taskDeadlineNotificationId(task.id));
      }
    });
  }

  @override
  Future<void> cancelTaskReminder(int taskId) async {
    if (!await _ensureInitialized()) return;
    await _runPlugin(() => _plugin.cancel(id: taskNotificationId(taskId)));
    await _runPlugin(
      () => _plugin.cancel(id: taskDeadlineNotificationId(taskId)),
    );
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
    final platformTzId = await _readPlatformTimeZoneId();
    _location = resolveLocalLocation(
      _clock(),
      platformTimeZoneId: platformTzId,
    );
    await _runPlugin(() async {
      final scheduleMode = await _androidScheduleMode();
      final offsetText = formatReminderOffset(
        effectiveMinutes,
        atZeroLabel: 'At class time',
      );
      final body = entry.location.isEmpty
          ? offsetText
          : '$offsetText · ${entry.location}';
      await _scheduleWithFallback(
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
        scheduleMode: scheduleMode,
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
