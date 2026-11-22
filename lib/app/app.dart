import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/core/theme/app_theme.dart';
import '../ui/features/brightspace/view_models/brightspace_providers.dart';
import '../ui/features/schedule/view_models/schedule_providers.dart';
import '../ui/features/tasks/view_models/task_providers.dart';
import 'providers.dart';
import 'router.dart';

class TaskspaceApp extends ConsumerStatefulWidget {
  const TaskspaceApp({super.key});

  @override
  ConsumerState<TaskspaceApp> createState() => _TaskspaceAppState();
}

class _TaskspaceAppState extends ConsumerState<TaskspaceApp>
    with WidgetsBindingObserver {
  bool _syncedStartupReminders = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      if (mounted) {
        unawaited(ref.read(brightspaceActionsProvider.notifier).autoSync());
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(ref.read(brightspaceActionsProvider.notifier).autoSync());
    }
  }

  void _syncRemindersIfReady() {
    if (_syncedStartupReminders) return;
    final tasks = ref.read(tasksProvider).asData?.value;
    final schedules = ref.read(schedulesProvider).asData?.value;
    if (tasks == null || schedules == null) return;
    _syncedStartupReminders = true;
    unawaited(
      ref
          .read(reminderSchedulerProvider)
          .resyncAll(tasks: tasks, schedules: schedules),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tasksProvider, (_, _) => _syncRemindersIfReady());
    ref.listen(schedulesProvider, (_, _) => _syncRemindersIfReady());
    return MaterialApp.router(
      title: 'Taskspace',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
