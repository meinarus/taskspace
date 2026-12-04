import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../domain/models/app_preferences.dart';
import '../../schedule/view_models/schedule_providers.dart';
import '../../tasks/view_models/task_providers.dart';

final appPreferencesStreamProvider = StreamProvider<AppPreferences>((ref) {
  return ref.watch(preferencesRepositoryProvider).watch();
});

final appPreferencesProvider = Provider<AppPreferences>((ref) {
  return ref.watch(appPreferencesStreamProvider).asData?.value ??
      AppPreferences.defaults;
});

final notificationsPermissionAllowedProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(reminderSchedulerProvider).areNotificationsEnabled(),
);

final settingsActionsProvider =
    NotifierProvider<SettingsActions, AsyncValue<void>>(SettingsActions.new);

class SettingsActions extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<void> setThemePreference(AppThemePreference preference) async {
    final current = ref.read(appPreferencesProvider);
    if (current.themePreference == preference) return;
    await _save(current.copyWith(themePreference: preference));
  }

  Future<void> setTaskRemindersEnabled(bool enabled) async {
    final current = ref.read(appPreferencesProvider);
    if (current.taskRemindersEnabled == enabled) return;
    await _save(current.copyWith(taskRemindersEnabled: enabled));

    final scheduler = ref.read(reminderSchedulerProvider);
    if (enabled) {
      await scheduler.requestPermission();
      if (ref.mounted) {
        ref.invalidate(notificationsPermissionAllowedProvider);
      }
    }
    final tasks = ref.read(tasksProvider).asData?.value;
    if (tasks == null) return;
    for (final task in tasks) {
      if (enabled) {
        await scheduler.syncTaskReminder(task);
      } else {
        await scheduler.cancelTaskReminder(task.id);
      }
    }
  }

  Future<void> setClassRemindersEnabled(bool enabled) async {
    final current = ref.read(appPreferencesProvider);
    if (current.classRemindersEnabled == enabled) return;
    await _save(current.copyWith(classRemindersEnabled: enabled));

    final scheduler = ref.read(reminderSchedulerProvider);
    if (enabled) {
      await scheduler.requestPermission();
      if (ref.mounted) {
        ref.invalidate(notificationsPermissionAllowedProvider);
      }
    }
    final schedules = ref.read(schedulesProvider).asData?.value;
    if (schedules == null) return;
    for (final entry in schedules) {
      if (enabled) {
        await scheduler.syncScheduleReminder(entry);
      } else {
        await scheduler.cancelScheduleReminder(entry.id);
      }
    }
  }

  Future<void> setReconnectNotificationsEnabled(bool enabled) async {
    final current = ref.read(appPreferencesProvider);
    if (current.reconnectNotificationsEnabled == enabled) return;
    await _save(current.copyWith(reconnectNotificationsEnabled: enabled));
    if (enabled) {
      await ref.read(reminderSchedulerProvider).requestPermission();
      if (ref.mounted) {
        ref.invalidate(notificationsPermissionAllowedProvider);
      }
    }
  }

  Future<void> _save(AppPreferences next) async {
    state = const AsyncLoading();
    try {
      await ref.read(preferencesRepositoryProvider).save(next);
      if (ref.mounted) state = const AsyncData(null);
    } catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
    }
  }
}
