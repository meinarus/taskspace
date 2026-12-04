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
      unawaited(
        ref.read(brightspaceActionsProvider.notifier).autoSync(force: true),
      );
      _syncPlannerServicesIfReady();
      final updater = ref.read(homeWidgetUpdaterProvider);
      _widgetClickSubscription = updater.widgetClicks.listen(_handleWidgetUri);
      final initialUri = await updater.initiallyLaunchedUri();
      if (mounted) _handleWidgetUri(initialUri);
    });
  }

  Future<void> _requestNotificationPermissionOnLaunch() async {
    await ref.read(reminderSchedulerProvider).requestPermission();
    if (mounted) {
      ref.invalidate(notificationsPermissionAllowedProvider);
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
      unawaited(ref.read(brightspaceActionsProvider.notifier).autoSync());
    }
  }

  void _syncPlannerServicesIfReady() {
    final tasks = ref.read(tasksProvider).asData?.value;
    final schedules = ref.read(schedulesProvider).asData?.value;
    if (tasks == null || schedules == null) return;
    final catalog =
        tasks.any((task) => !task.isCompleted && task.subjectId != null)
        ? ref.read(organizationCatalogProvider).asData?.value
        : null;
    if (!_syncedStartupReminders) {
      _syncedStartupReminders = true;
      final prefs = ref.read(appPreferencesProvider);
      unawaited(
        ref
            .read(reminderSchedulerProvider)
            .resyncAll(
              tasks: prefs.taskRemindersEnabled ? tasks : const [],
              schedules: prefs.classRemindersEnabled ? schedules : const [],
            ),
      );
    }
    unawaited(
      ref
          .read(homeWidgetUpdaterProvider)
          .updateWidgets(tasks: tasks, schedules: schedules, catalog: catalog),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tasksProvider, (_, _) => _syncPlannerServicesIfReady());
    ref.listen(schedulesProvider, (_, _) => _syncPlannerServicesIfReady());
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
