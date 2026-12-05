import 'package:material_ui/material_ui.dart';

import 'reminder.dart' as reminder;

enum AppThemePreference {
  system('System', ThemeMode.system),
  light('Light', ThemeMode.light),
  dark('Dark', ThemeMode.dark);

  const AppThemePreference(this.label, this.themeMode);

  final String label;
  final ThemeMode themeMode;

  static AppThemePreference fromName(String? raw) => values.firstWhere(
    (value) => value.name == raw,
    orElse: () => AppThemePreference.system,
  );
}

class AppPreferences {
  const AppPreferences({
    this.themePreference = AppThemePreference.system,
    this.taskRemindersEnabled = true,
    this.classRemindersEnabled = true,
    this.reconnectNotificationsEnabled = true,
    this.defaultTaskReminderMinutes = reminder.defaultTaskReminderMinutes,
    this.defaultClassReminderMinutes = reminder.defaultClassReminderMinutes,
  });

  static const defaults = AppPreferences();

  final AppThemePreference themePreference;
  final bool taskRemindersEnabled;
  final bool classRemindersEnabled;
  final bool reconnectNotificationsEnabled;
  final int? defaultTaskReminderMinutes;
  final int? defaultClassReminderMinutes;

  ThemeMode get themeMode => themePreference.themeMode;

  AppPreferences copyWith({
    AppThemePreference? themePreference,
    bool? taskRemindersEnabled,
    bool? classRemindersEnabled,
    bool? reconnectNotificationsEnabled,
    int? defaultTaskReminderMinutes,
    bool clearDefaultTaskReminder = false,
    int? defaultClassReminderMinutes,
    bool clearDefaultClassReminder = false,
  }) => AppPreferences(
    themePreference: themePreference ?? this.themePreference,
    taskRemindersEnabled: taskRemindersEnabled ?? this.taskRemindersEnabled,
    classRemindersEnabled: classRemindersEnabled ?? this.classRemindersEnabled,
    reconnectNotificationsEnabled:
        reconnectNotificationsEnabled ?? this.reconnectNotificationsEnabled,
    defaultTaskReminderMinutes: clearDefaultTaskReminder
        ? null
        : (defaultTaskReminderMinutes ?? this.defaultTaskReminderMinutes),
    defaultClassReminderMinutes: clearDefaultClassReminder
        ? null
        : (defaultClassReminderMinutes ?? this.defaultClassReminderMinutes),
  );

  Map<String, Object?> toJson() => {
    'themePreference': themePreference.name,
    'taskRemindersEnabled': taskRemindersEnabled,
    'classRemindersEnabled': classRemindersEnabled,
    'reconnectNotificationsEnabled': reconnectNotificationsEnabled,
    'defaultTaskReminderMinutes': defaultTaskReminderMinutes,
    'defaultClassReminderMinutes': defaultClassReminderMinutes,
  };

  static int? _parseOptionalMinutes(
    Map<String, Object?> json,
    String key,
    int fallback,
  ) {
    if (!json.containsKey(key)) return fallback;
    final raw = json[key];
    if (raw == null) return null;
    if (raw is int && raw >= 0) return raw;
    return fallback;
  }

  factory AppPreferences.fromJson(Map<String, Object?> json) => AppPreferences(
    themePreference: AppThemePreference.fromName(
      json['themePreference'] as String?,
    ),
    taskRemindersEnabled: json['taskRemindersEnabled'] is bool
        ? json['taskRemindersEnabled']! as bool
        : true,
    classRemindersEnabled: json['classRemindersEnabled'] is bool
        ? json['classRemindersEnabled']! as bool
        : true,
    reconnectNotificationsEnabled: json['reconnectNotificationsEnabled'] is bool
        ? json['reconnectNotificationsEnabled']! as bool
        : true,
    defaultTaskReminderMinutes: _parseOptionalTaskEarlyMinutes(
      json,
      'defaultTaskReminderMinutes',
      reminder.defaultTaskReminderMinutes,
    ),
    defaultClassReminderMinutes: _parseOptionalMinutes(
      json,
      'defaultClassReminderMinutes',
      reminder.defaultClassReminderMinutes,
    ),
  );

  static int? _parseOptionalTaskEarlyMinutes(
    Map<String, Object?> json,
    String key,
    int fallback,
  ) {
    final parsed = _parseOptionalMinutes(json, key, fallback);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  @override
  bool operator ==(Object other) =>
      other is AppPreferences &&
      other.themePreference == themePreference &&
      other.taskRemindersEnabled == taskRemindersEnabled &&
      other.classRemindersEnabled == classRemindersEnabled &&
      other.reconnectNotificationsEnabled == reconnectNotificationsEnabled &&
      other.defaultTaskReminderMinutes == defaultTaskReminderMinutes &&
      other.defaultClassReminderMinutes == defaultClassReminderMinutes;

  @override
  int get hashCode => Object.hash(
    themePreference,
    taskRemindersEnabled,
    classRemindersEnabled,
    reconnectNotificationsEnabled,
    defaultTaskReminderMinutes,
    defaultClassReminderMinutes,
  );
}
