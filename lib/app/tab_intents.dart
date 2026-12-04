import 'package:flutter_riverpod/flutter_riverpod.dart';

enum TasksQuickFilter {
  all,
  highPriority,
  dueSoon,
  today,
  overdue,
  upcoming,
  completed,
}

class TasksTabIntent {
  const TasksTabIntent(this.filter, {this.referenceNow});

  final TasksQuickFilter filter;
  final DateTime? referenceNow;
}

enum ScheduleTabMode { calendar, classes }

class ScheduleTabIntent {
  const ScheduleTabIntent(this.mode, {this.focusDate});

  final ScheduleTabMode mode;
  final DateTime? focusDate;
}

class TasksFilterIntentNotifier extends Notifier<TasksTabIntent?> {
  @override
  TasksTabIntent? build() => null;

  void request(TasksQuickFilter filter, {DateTime? referenceNow}) =>
      state = TasksTabIntent(filter, referenceNow: referenceNow);

  void clear() => state = null;
}

final tasksFilterIntentProvider =
    NotifierProvider<TasksFilterIntentNotifier, TasksTabIntent?>(
      TasksFilterIntentNotifier.new,
    );

class ScheduleTabIntentNotifier extends Notifier<ScheduleTabIntent?> {
  @override
  ScheduleTabIntent? build() => null;

  void request(ScheduleTabMode mode, {DateTime? focusDate}) =>
      state = ScheduleTabIntent(mode, focusDate: focusDate);

  void clear() => state = null;
}

final scheduleTabIntentProvider =
    NotifierProvider<ScheduleTabIntentNotifier, ScheduleTabIntent?>(
      ScheduleTabIntentNotifier.new,
    );
