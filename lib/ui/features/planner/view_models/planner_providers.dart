import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../domain/models/class_schedule.dart';
import '../../../../domain/models/planner_task.dart';
import '../../home/view_models/home_overview_providers.dart';
import '../../schedule/view_models/schedule_providers.dart';
import '../../tasks/view_models/task_providers.dart';

enum PlannerViewMode { day, week }

DateTime normalizeDate(DateTime date) =>
    DateTime(date.year, date.month, date.day);

DateTime addCalendarDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

DateTime startOfWeek(DateTime date) =>
    DateTime(date.year, date.month, date.day - (date.weekday - 1));

List<DateTime> monthCalendarDays(DateTime month) {
  final firstOfMonth = DateTime(month.year, month.month, 1);
  final lastOfMonth = DateTime(month.year, month.month + 1, 0);
  final gridStart = addCalendarDays(firstOfMonth, -(firstOfMonth.weekday - 1));
  final gridEnd = addCalendarDays(
    lastOfMonth,
    DateTime.sunday - lastOfMonth.weekday,
  );
  final totalDays =
      DateTime.utc(gridEnd.year, gridEnd.month, gridEnd.day)
          .difference(
            DateTime.utc(gridStart.year, gridStart.month, gridStart.day),
          )
          .inDays +
      1;
  return List.unmodifiable([
    for (var i = 0; i < totalDays; i++) addCalendarDays(gridStart, i),
  ]);
}

enum PlannerDayTaskRole {
  due('Due'),
  planned('Planned'),
  dueAndPlanned('Due · Planned');

  const PlannerDayTaskRole(this.label);
  final String label;
}

class PlannerDayMarkers {
  const PlannerDayMarkers({
    this.hasClasses = false,
    this.hasUpcomingIncompleteTask = false,
    this.hasOverdueTask = false,
    this.hasCompletedTask = false,
    this.classCount = 0,
    this.upcomingTaskCount = 0,
    this.overdueTaskCount = 0,
  });

  final bool hasClasses;
  final bool hasUpcomingIncompleteTask;
  final bool hasOverdueTask;
  final bool hasCompletedTask;
  final int classCount;
  final int upcomingTaskCount;
  final int overdueTaskCount;

  bool get hasIncompleteTask => hasOverdueTask || hasUpcomingIncompleteTask;
  bool get hasAnyActivity => hasClasses || hasIncompleteTask;
}

class PlannerDayAgenda {
  const PlannerDayAgenda({
    required this.date,
    required this.isToday,
    required this.classes,
    required this.tasks,
  });

  final DateTime date;
  final bool isToday;
  final List<ClassScheduleEntry> classes;
  final List<PlannerTask> tasks;

  bool get isEmpty => classes.isEmpty && tasks.isEmpty;

  bool isDueOnDay(PlannerTask task) =>
      task.dueAt != null && normalizeDate(task.dueAt!) == date;

  bool isPlannedOnDay(PlannerTask task) =>
      task.doAt != null && normalizeDate(task.doAt!) == date;

  PlannerDayTaskRole? taskRoleOnDay(PlannerTask task) {
    final due = isDueOnDay(task);
    final planned = isPlannedOnDay(task);
    if (due && planned) return PlannerDayTaskRole.dueAndPlanned;
    if (due) return PlannerDayTaskRole.due;
    if (planned) return PlannerDayTaskRole.planned;
    return null;
  }
}

class PlannerSnapshot {
  PlannerSnapshot({
    required this.now,
    required List<PlannerTask> tasks,
    required List<ClassScheduleEntry> schedules,
  }) : _tasksByDate = _groupTasksByDate(tasks),
       _classesByWeekday = _groupClassesByWeekday(schedules);

  final DateTime now;
  final Map<DateTime, List<PlannerTask>> _tasksByDate;
  final Map<Weekday, List<ClassScheduleEntry>> _classesByWeekday;

  DateTime get today => normalizeDate(now);
  int get nowMinutes => now.hour * 60 + now.minute;

  PlannerDayAgenda dayAgenda(DateTime date) {
    final target = normalizeDate(date);
    final weekday = Weekday.fromIso(target.weekday);
    return PlannerDayAgenda(
      date: target,
      isToday: target == today,
      classes: _classesByWeekday[weekday] ?? const [],
      tasks: _tasksByDate[target] ?? const [],
    );
  }

  List<PlannerDayAgenda> weekAgenda(DateTime weekStart) {
    final start = startOfWeek(weekStart);
    return List.unmodifiable([
      for (var i = 0; i < 7; i++) dayAgenda(addCalendarDays(start, i)),
    ]);
  }

  List<PlannerDayAgenda> monthTaskAgendas(DateTime month) {
    final dates =
        _tasksByDate.keys
            .where((day) => day.year == month.year && day.month == month.month)
            .toList()
          ..sort();
    return List.unmodifiable([
      for (final day in dates)
        if (_tasksByDate[day] case final tasks? when tasks.isNotEmpty)
          PlannerDayAgenda(
            date: day,
            isToday: day == today,
            classes: const [],
            tasks: tasks,
          ),
    ]);
  }

  PlannerDayMarkers markersFor(DateTime date) {
    final target = normalizeDate(date);
    final classes = _classesByWeekday[Weekday.fromIso(target.weekday)];
    final tasks = _tasksByDate[target];
    var upcomingTaskCount = 0;
    var overdueTaskCount = 0;
    var hasCompleted = false;
    if (tasks != null) {
      for (final task in tasks) {
        if (task.isCompleted) {
          hasCompleted = true;
          continue;
        }
        final isOverdueOnTarget =
            task.dueAt != null &&
            normalizeDate(task.dueAt!) == target &&
            task.dueAt!.isBefore(now);
        if (isOverdueOnTarget) {
          overdueTaskCount++;
        } else {
          upcomingTaskCount++;
        }
      }
    }
    final classCount = classes?.length ?? 0;
    return PlannerDayMarkers(
      hasClasses: classCount > 0,
      hasUpcomingIncompleteTask: upcomingTaskCount > 0,
      hasOverdueTask: overdueTaskCount > 0,
      hasCompletedTask: hasCompleted,
      classCount: classCount,
      upcomingTaskCount: upcomingTaskCount,
      overdueTaskCount: overdueTaskCount,
    );
  }

  static Map<DateTime, List<PlannerTask>> _groupTasksByDate(
    List<PlannerTask> tasks,
  ) {
    final grouped = <DateTime, List<PlannerTask>>{};
    for (final task in tasks) {
      final dueAt = task.dueAt;
      final doAt = task.doAt;
      final dates = <DateTime>{};
      if (dueAt != null) dates.add(normalizeDate(dueAt));
      if (doAt != null) dates.add(normalizeDate(doAt));
      for (final day in dates) {
        (grouped[day] ??= []).add(task);
      }
    }
    for (final entry in grouped.entries) {
      final day = entry.key;
      entry.value.sort((a, b) {
        if (a.isCompleted != b.isCompleted) {
          return a.isCompleted ? 1 : -1;
        }
        final aDate = (a.dueAt != null && normalizeDate(a.dueAt!) == day)
            ? a.dueAt!
            : (a.doAt ?? a.dueAt!);
        final bDate = (b.dueAt != null && normalizeDate(b.dueAt!) == day)
            ? b.dueAt!
            : (b.doAt ?? b.dueAt!);
        final cmp = aDate.compareTo(bDate);
        if (cmp != 0) return cmp;
        final priority = b.priority.index.compareTo(a.priority.index);
        if (priority != 0) return priority;
        return a.id.compareTo(b.id);
      });
    }
    return {
      for (final entry in grouped.entries)
        entry.key: List.unmodifiable(entry.value),
    };
  }

  static Map<Weekday, List<ClassScheduleEntry>> _groupClassesByWeekday(
    List<ClassScheduleEntry> schedules,
  ) {
    final grouped = <Weekday, List<ClassScheduleEntry>>{};
    for (final entry in schedules) {
      (grouped[entry.day] ??= []).add(entry);
    }
    for (final list in grouped.values) {
      list.sort((a, b) {
        final start = a.startMinutes.compareTo(b.startMinutes);
        if (start != 0) return start;
        final end = a.endMinutes.compareTo(b.endMinutes);
        if (end != 0) return end;
        return a.subjectName.toLowerCase().compareTo(
          b.subjectName.toLowerCase(),
        );
      });
    }
    return {
      for (final entry in grouped.entries)
        entry.key: List.unmodifiable(entry.value),
    };
  }
}

final plannerSnapshotProvider =
    Provider.autoDispose<AsyncValue<PlannerSnapshot>>((ref) {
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
        PlannerSnapshot(now: clock(), tasks: tasks, schedules: schedules),
      );
    });
