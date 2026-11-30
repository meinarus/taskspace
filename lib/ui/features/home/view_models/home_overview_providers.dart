import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../domain/models/class_schedule.dart';
import '../../../../domain/models/planner_task.dart';
import '../../schedule/view_models/schedule_providers.dart';
import '../../tasks/view_models/task_providers.dart';

final homeClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

enum HomeTimelineKind { classSession, taskDue, taskDo }

class HomeTimelineItem {
  const HomeTimelineItem._({
    required this.kind,
    required this.sortMinutes,
    this.schedule,
    this.task,
  });

  factory HomeTimelineItem.classSession(ClassScheduleEntry entry) =>
      HomeTimelineItem._(
        kind: HomeTimelineKind.classSession,
        sortMinutes: entry.startMinutes,
        schedule: entry,
      );

  factory HomeTimelineItem.taskDue(PlannerTask task) {
    final due = task.dueAt!;
    return HomeTimelineItem._(
      kind: HomeTimelineKind.taskDue,
      sortMinutes: due.hour * 60 + due.minute,
      task: task,
    );
  }

  factory HomeTimelineItem.taskDo(PlannerTask task) {
    final doAt = task.doAt!;
    final mins = doAt.hour * 60 + doAt.minute;
    return HomeTimelineItem._(
      kind: HomeTimelineKind.taskDo,
      sortMinutes: mins == 0 ? 8 * 60 : mins,
      task: task,
    );
  }

  final HomeTimelineKind kind;
  final int sortMinutes;
  final ClassScheduleEntry? schedule;
  final PlannerTask? task;
}

class HomeOverviewData {
  const HomeOverviewData({
    required this.now,
    required this.todayClasses,
    required this.overdueTasks,
    required this.upcomingTasks,
    this.todayDueTasks = const [],
    this.futureUpcomingTasks = const [],
    this.todayDoTasks = const [],
    this.upcomingDoTasks = const [],
    this.todayTimeline = const [],
  });

  final DateTime now;
  final List<ClassScheduleEntry> todayClasses;
  final List<PlannerTask> overdueTasks;
  final List<PlannerTask> upcomingTasks;
  final List<PlannerTask> todayDueTasks;
  final List<PlannerTask> futureUpcomingTasks;
  final List<PlannerTask> todayDoTasks;
  final List<PlannerTask> upcomingDoTasks;
  final List<HomeTimelineItem> todayTimeline;

  int get nowMinutes => now.hour * 60 + now.minute;
}

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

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

  final todayStart = DateTime(now.year, now.month, now.day);
  final windowEndDate = todayStart.add(upcomingWindow);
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

  final todayDueTasks = [
    for (final task in upcomingTasks)
      if (_isSameDay(task.dueAt!, now)) task,
  ];
  final futureUpcomingTasks = [
    for (final task in upcomingTasks)
      if (!_isSameDay(task.dueAt!, now)) task,
  ];

  final shownIds = <int>{
    for (final task in overdueTasks) task.id,
    for (final task in todayDueTasks) task.id,
  };

  final todayDoTasks =
      tasks
          .where(
            (task) =>
                !task.isCompleted &&
                !shownIds.contains(task.id) &&
                task.doAt != null &&
                _isSameDay(task.doAt!, now),
          )
          .toList()
        ..sort((a, b) {
          final priority = b.priority.index.compareTo(a.priority.index);
          if (priority != 0) return priority;
          return a.id.compareTo(b.id);
        });
  for (final task in todayDoTasks) {
    shownIds.add(task.id);
  }

  final upcomingDoTasks =
      tasks
          .where(
            (task) =>
                !task.isCompleted &&
                !shownIds.contains(task.id) &&
                task.doAt != null &&
                task.doAt!.isAfter(todayStart) &&
                !task.doAt!.isAfter(windowEnd),
          )
          .toList()
        ..sort((a, b) {
          final cmp = a.doAt!.compareTo(b.doAt!);
          if (cmp != 0) return cmp;
          return b.priority.index.compareTo(a.priority.index);
        });

  final timeline =
      <HomeTimelineItem>[
        for (final entry in todayClasses) HomeTimelineItem.classSession(entry),
        for (final task in todayDueTasks) HomeTimelineItem.taskDue(task),
        for (final task in todayDoTasks) HomeTimelineItem.taskDo(task),
      ]..sort((a, b) {
        final time = a.sortMinutes.compareTo(b.sortMinutes);
        if (time != 0) return time;
        return a.kind.index.compareTo(b.kind.index);
      });

  return HomeOverviewData(
    now: now,
    todayClasses: List.unmodifiable(todayClasses),
    overdueTasks: List.unmodifiable(overdueTasks),
    upcomingTasks: List.unmodifiable(upcomingTasks),
    todayDueTasks: List.unmodifiable(todayDueTasks),
    futureUpcomingTasks: List.unmodifiable(futureUpcomingTasks),
    todayDoTasks: List.unmodifiable(todayDoTasks),
    upcomingDoTasks: List.unmodifiable(upcomingDoTasks),
    todayTimeline: List.unmodifiable(timeline),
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
