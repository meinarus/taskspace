import 'package:flutter_riverpod/flutter_riverpod.dart';

enum TasksQuickFilter {
  all,
  highPriority,
  dueSoon,
  overdue,
  upcoming,
  completed,
}

enum ScheduleTabMode { today, week, classes }

class TasksFilterIntentNotifier extends Notifier<TasksQuickFilter?> {
  @override
  TasksQuickFilter? build() => null;

  void request(TasksQuickFilter filter) => state = filter;

  void clear() => state = null;
}

final tasksFilterIntentProvider =
    NotifierProvider<TasksFilterIntentNotifier, TasksQuickFilter?>(
      TasksFilterIntentNotifier.new,
    );

class ScheduleTabIntentNotifier extends Notifier<ScheduleTabMode?> {
  @override
  ScheduleTabMode? build() => null;

  void request(ScheduleTabMode mode) => state = mode;

  void clear() => state = null;
}

final scheduleTabIntentProvider =
    NotifierProvider<ScheduleTabIntentNotifier, ScheduleTabMode?>(
      ScheduleTabIntentNotifier.new,
    );
