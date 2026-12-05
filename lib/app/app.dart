import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/services/home_widget_updater.dart';
import '../ui/core/theme/app_theme.dart';
import '../ui/features/brightspace/view_models/brightspace_providers.dart';
import '../ui/features/organization/view_models/organization_providers.dart';
import '../ui/features/schedule/view_models/schedule_providers.dart';
import '../ui/features/settings/view_models/settings_providers.dart';
import '../ui/features/tasks/view_models/task_providers.dart';
import 'providers.dart';
import 'router.dart';
import 'tab_intents.dart';

class TaskspaceApp extends ConsumerStatefulWidget {
  const TaskspaceApp({super.key});

  @override
  ConsumerState<TaskspaceApp> createState() => _TaskspaceAppState();
}

class _TaskspaceAppState extends ConsumerState<TaskspaceApp>
    with WidgetsBindingObserver {
  bool _syncedStartupReminders = false;
  StreamSubscription<Uri?>? _widgetClickSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_requestNotificationPermissionOnLaunch());
    });
    Future.microtask(() async {
      if (!mounted) return;
      unawaited(_resyncStartupReminders());
      unawaited(
        ref.read(brightspaceActionsProvider.notifier).autoSync(force: true),
      );
      _syncWidgetsIfReady();
      final updater = ref.read(homeWidgetUpdaterProvider);
      _widgetClickSubscription = updater.widgetClicks.listen(_handleWidgetUri);
      final initialUri = await updater.initiallyLaunchedUri();
      if (mounted) _handleWidgetUri(initialUri);
    });
  }

  Future<void> _requestNotificationPermissionOnLaunch() async {
    final scheduler = ref.read(reminderSchedulerProvider);
    final wasAllowed = await scheduler.areNotificationsEnabled();
    final granted = await scheduler.requestPermission();
    if (!mounted) return;
    ref.invalidate(notificationsPermissionAllowedProvider);
    if (!wasAllowed && granted == true) {
      unawaited(_resyncReminders());
    }
  }

  Future<void> _resyncStartupReminders() async {
    if (_syncedStartupReminders || !mounted) return;
    _syncedStartupReminders = true;
    await _resyncReminders();
  }

  Future<void> _resyncReminders() async {
    if (!mounted) return;
    final mutex = ref.read(remindersMutexProvider);
    final prefsRepo = ref.read(preferencesRepositoryProvider);
    final scheduler = ref.read(reminderSchedulerProvider);
    final taskRepo = ref.read(taskRepositoryProvider);
    final scheduleRepo = ref.read(scheduleRepositoryProvider);
    try {
      await mutex.synchronized(() async {
        final prefs = await prefsRepo.load(forceRefresh: true);
        final tasks = await taskRepo.listTasks();
        final schedules = await scheduleRepo.listSchedules();
        await scheduler.resyncAll(
          tasks: tasks,
          schedules: schedules,
          taskRemindersEnabled: prefs.taskRemindersEnabled,
          classRemindersEnabled: prefs.classRemindersEnabled,
          defaultTaskMinutes: prefs.defaultTaskReminderMinutes,
          defaultClassMinutes: prefs.defaultClassReminderMinutes,
          cancelUnscheduled: false,
        );
      });
    } catch (_) {
      // Routine reminder resync failures must not crash the app shell.
    }
  }

  @override
  void dispose() {
    unawaited(_widgetClickSubscription?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _handleWidgetUri(Uri? uri) {
    final route = routePathFromWidgetUri(uri);
    if (route == null || !mounted) return;
    if (route == '/schedule') {
      ref
          .read(scheduleTabIntentProvider.notifier)
          .request(ScheduleTabMode.classes);
    } else if (route == '/planner') {
      ref
          .read(scheduleTabIntentProvider.notifier)
          .request(ScheduleTabMode.calendar);
    }
    ref.read(routerProvider).go(route);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      // Background coursework sync writes through a separate connection.
      ref.invalidate(tasksProvider);
      ref.invalidate(taskProvider);
      ref.invalidate(organizationCatalogProvider);
      ref.invalidate(brightspaceAccountProvider);
      ref.invalidate(notificationsPermissionAllowedProvider);
      unawaited(_resyncReminders());
      unawaited(ref.read(brightspaceActionsProvider.notifier).autoSync());
    }
  }

  void _syncWidgetsIfReady() {
    final tasks = ref.read(tasksProvider).asData?.value;
    final schedules = ref.read(schedulesProvider).asData?.value;
    if (tasks == null || schedules == null) return;
    final catalog =
        tasks.any((task) => !task.isCompleted && task.subjectId != null)
        ? ref.read(organizationCatalogProvider).asData?.value
        : null;
    unawaited(
      ref
          .read(homeWidgetUpdaterProvider)
          .updateWidgets(tasks: tasks, schedules: schedules, catalog: catalog),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tasksProvider, (_, _) => _syncWidgetsIfReady());
    ref.listen(schedulesProvider, (_, _) => _syncWidgetsIfReady());
    final preferences = ref.watch(appPreferencesProvider);
    return MaterialApp.router(
      title: 'Taskspace',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: preferences.themeMode,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
