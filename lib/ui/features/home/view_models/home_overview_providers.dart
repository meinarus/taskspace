import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../domain/models/class_schedule.dart';
import '../../../../domain/models/planner_task.dart';
import '../../schedule/view_models/schedule_providers.dart';
import '../../tasks/view_models/task_providers.dart';

final homeClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

class HomeOverviewData {
  const HomeOverviewData({
    required this.now,
    required this.todayClasses,
    required this.overdueTasks,
    required this.upcomingTasks,
  });

  final DateTime now;
  final List<ClassScheduleEntry> todayClasses;
  final List<PlannerTask> overdueTasks;
  final List<PlannerTask> upcomingTasks;

  int get nowMinutes => now.hour * 60 + now.minute;
}

HomeOverviewData buildHomeOverview({
  required List<PlannerTask> tasks,
  required List<ClassScheduleEntry> schedules,
  required DateTime now,
  Duration upcomingWindow = const Duration(days: 7),
}) {
  final today = Weekday.fromIso(now.weekday);
  final todayClasses = schedules.where((entry) => entry.day == today).toList()
    ..sort((a, b) {
      final start = a.startMinutes.compareTo(b.startMinutes);
      if (start != 0) return start;
      final end = a.endMinutes.compareTo(b.endMinutes);
      if (end != 0) return end;
      return a.subjectName.toLowerCase().compareTo(b.subjectName.toLowerCase());
    });

  int compareTasksByDue(PlannerTask a, PlannerTask b) {
    final due = a.dueAt!.compareTo(b.dueAt!);
    if (due != 0) return due;
    final priority = b.priority.index.compareTo(a.priority.index);
    if (priority != 0) return priority;
    return a.id.compareTo(b.id);
  }

  final overdueTasks =
      tasks
          .where(
            (task) =>
                !task.isCompleted &&
                task.dueAt != null &&
                task.dueAt!.isBefore(now),
          )
          .toList()
        ..sort(compareTasksByDue);

  final windowEndDate = DateTime(
    now.year,
    now.month,
    now.day,
  ).add(upcomingWindow);
  final windowEnd = DateTime(
    windowEndDate.year,
    windowEndDate.month,
    windowEndDate.day,
    23,
    59,
    59,
    999,
  );
  final upcomingTasks =
      tasks
          .where(
            (task) =>
                !task.isCompleted &&
                task.dueAt != null &&
                !task.dueAt!.isBefore(now) &&
                !task.dueAt!.isAfter(windowEnd),
          )
          .toList()
        ..sort(compareTasksByDue);

  return HomeOverviewData(
    now: now,
    todayClasses: List.unmodifiable(todayClasses),
    overdueTasks: List.unmodifiable(overdueTasks),
    upcomingTasks: List.unmodifiable(upcomingTasks),
  );
}

final homeOverviewProvider = Provider.autoDispose<AsyncValue<HomeOverviewData>>(
  (ref) {
    final tasksAsync = ref.watch(tasksProvider);
    final schedulesAsync = ref.watch(schedulesProvider);
    final clock = ref.watch(homeClockProvider);

    if (tasksAsync.hasError && !tasksAsync.hasValue) {
      return AsyncError(tasksAsync.error!, tasksAsync.stackTrace!);
    }
    if (schedulesAsync.hasError && !schedulesAsync.hasValue) {
      return AsyncError(schedulesAsync.error!, schedulesAsync.stackTrace!);
    }
    final tasks = tasksAsync.asData?.value;
    final schedules = schedulesAsync.asData?.value;
    if (tasks == null || schedules == null) {
      return const AsyncLoading();
    }
    return AsyncData(
      buildHomeOverview(tasks: tasks, schedules: schedules, now: clock()),
    );
  },
);
