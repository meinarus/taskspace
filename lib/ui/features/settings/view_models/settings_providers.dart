import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../domain/models/app_preferences.dart';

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
    final current = await ref.read(preferencesRepositoryProvider).load();
    if (current.themePreference == preference) return;
    await _save(current.copyWith(themePreference: preference));
  }

  Future<void> setTaskRemindersEnabled(bool enabled) async {
    final mutex = ref.read(remindersMutexProvider);
    final prefsRepo = ref.read(preferencesRepositoryProvider);
    final scheduler = ref.read(reminderSchedulerProvider);
    final taskRepo = ref.read(taskRepositoryProvider);

    var changed = false;
    await mutex.synchronized(() async {
      final current = await prefsRepo.load(forceRefresh: true);
      if (current.taskRemindersEnabled == enabled) return;
      changed = true;
      final next = current.copyWith(taskRemindersEnabled: enabled);
      await _save(next);
      final tasks = await taskRepo.listTasks();
      await scheduler.resyncAll(
        tasks: tasks,
        schedules: const [],
        taskRemindersEnabled: next.taskRemindersEnabled,
        classRemindersEnabled: next.classRemindersEnabled,
        defaultTaskMinutes: next.defaultTaskReminderMinutes,
        defaultClassMinutes: next.defaultClassReminderMinutes,
        cancelUnscheduled: true,
      );
    });

    if (changed && enabled) {
      await scheduler.requestPermission();
      if (ref.mounted) {
        ref.invalidate(notificationsPermissionAllowedProvider);
      }
    }
  }

  Future<void> setDefaultTaskReminderMinutes(int? minutes) async {
    final mutex = ref.read(remindersMutexProvider);
    final prefsRepo = ref.read(preferencesRepositoryProvider);
    final scheduler = ref.read(reminderSchedulerProvider);
    final taskRepo = ref.read(taskRepositoryProvider);

    await mutex.synchronized(() async {
      final current = await prefsRepo.load(forceRefresh: true);
      if (current.defaultTaskReminderMinutes == minutes) return;
      final next = minutes == null
          ? current.copyWith(clearDefaultTaskReminder: true)
          : current.copyWith(defaultTaskReminderMinutes: minutes);
      await _save(next);
      final tasks = await taskRepo.listTasks();
      await scheduler.resyncAll(
        tasks: tasks,
        schedules: const [],
        taskRemindersEnabled: next.taskRemindersEnabled,
        classRemindersEnabled: next.classRemindersEnabled,
        defaultTaskMinutes: next.defaultTaskReminderMinutes,
        defaultClassMinutes: next.defaultClassReminderMinutes,
        cancelUnscheduled: true,
      );
    });
  }

  Future<void> setClassRemindersEnabled(bool enabled) async {
    final mutex = ref.read(remindersMutexProvider);
    final prefsRepo = ref.read(preferencesRepositoryProvider);
    final scheduler = ref.read(reminderSchedulerProvider);
    final scheduleRepo = ref.read(scheduleRepositoryProvider);

    var changed = false;
    await mutex.synchronized(() async {
      final current = await prefsRepo.load(forceRefresh: true);
      if (current.classRemindersEnabled == enabled) return;
      changed = true;
      final next = current.copyWith(classRemindersEnabled: enabled);
      await _save(next);
      final schedules = await scheduleRepo.listSchedules();
      await scheduler.resyncAll(
        tasks: const [],
        schedules: schedules,
        taskRemindersEnabled: next.taskRemindersEnabled,
        classRemindersEnabled: next.classRemindersEnabled,
        defaultTaskMinutes: next.defaultTaskReminderMinutes,
        defaultClassMinutes: next.defaultClassReminderMinutes,
        cancelUnscheduled: true,
      );
    });

    if (changed && enabled) {
      await scheduler.requestPermission();
      if (ref.mounted) {
        ref.invalidate(notificationsPermissionAllowedProvider);
      }
    }
  }

  Future<void> setDefaultClassReminderMinutes(int? minutes) async {
    final mutex = ref.read(remindersMutexProvider);
    final prefsRepo = ref.read(preferencesRepositoryProvider);
    final scheduler = ref.read(reminderSchedulerProvider);
    final scheduleRepo = ref.read(scheduleRepositoryProvider);

    await mutex.synchronized(() async {
      final current = await prefsRepo.load(forceRefresh: true);
      if (current.defaultClassReminderMinutes == minutes) return;
      final next = minutes == null
          ? current.copyWith(clearDefaultClassReminder: true)
          : current.copyWith(defaultClassReminderMinutes: minutes);
      await _save(next);
      final schedules = await scheduleRepo.listSchedules();
      await scheduler.resyncAll(
        tasks: const [],
        schedules: schedules,
        taskRemindersEnabled: next.taskRemindersEnabled,
        classRemindersEnabled: next.classRemindersEnabled,
        defaultTaskMinutes: next.defaultTaskReminderMinutes,
        defaultClassMinutes: next.defaultClassReminderMinutes,
        cancelUnscheduled: true,
      );
    });
  }

  Future<void> setReconnectNotificationsEnabled(bool enabled) async {
    final current = await ref.read(preferencesRepositoryProvider).load();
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
