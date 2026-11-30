import 'package:material_ui/material_ui.dart';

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
  });

  static const defaults = AppPreferences();

  final AppThemePreference themePreference;
  final bool taskRemindersEnabled;
  final bool classRemindersEnabled;
  final bool reconnectNotificationsEnabled;

  ThemeMode get themeMode => themePreference.themeMode;

  AppPreferences copyWith({
    AppThemePreference? themePreference,
    bool? taskRemindersEnabled,
    bool? classRemindersEnabled,
    bool? reconnectNotificationsEnabled,
  }) => AppPreferences(
    themePreference: themePreference ?? this.themePreference,
    taskRemindersEnabled: taskRemindersEnabled ?? this.taskRemindersEnabled,
    classRemindersEnabled: classRemindersEnabled ?? this.classRemindersEnabled,
    reconnectNotificationsEnabled:
        reconnectNotificationsEnabled ?? this.reconnectNotificationsEnabled,
  );

  Map<String, Object?> toJson() => {
    'themePreference': themePreference.name,
    'taskRemindersEnabled': taskRemindersEnabled,
    'classRemindersEnabled': classRemindersEnabled,
    'reconnectNotificationsEnabled': reconnectNotificationsEnabled,
  };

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
  );

  @override
  bool operator ==(Object other) =>
      other is AppPreferences &&
      other.themePreference == themePreference &&
      other.taskRemindersEnabled == taskRemindersEnabled &&
      other.classRemindersEnabled == classRemindersEnabled &&
      other.reconnectNotificationsEnabled == reconnectNotificationsEnabled;

  @override
  int get hashCode => Object.hash(
    themePreference,
    taskRemindersEnabled,
    classRemindersEnabled,
    reconnectNotificationsEnabled,
  );
}
