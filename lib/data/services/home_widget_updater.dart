import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import '../../domain/models/class_schedule.dart';
import '../../domain/models/planner_task.dart';
import '../../domain/models/task_organization.dart';

const String tasksWidgetAndroidProvider =
    'com.taskspace.taskspace.TasksWidgetProvider';
const String scheduleWidgetAndroidProvider =
    'com.taskspace.taskspace.ScheduleWidgetProvider';

const String tasksWidgetDataKey = 'tasks_widget_payload';
const String scheduleWidgetDataKey = 'schedule_widget_payload';

String? routePathFromWidgetUri(Uri? uri) {
  if (uri == null) return null;
  if (uri.scheme != 'taskspace' || uri.host != 'widget') {
    return null;
  }
  final segment = uri.pathSegments.isEmpty ? '' : uri.pathSegments.first;
  return switch (segment) {
    'tasks' => '/tasks',
    'schedule' => '/schedule',
    'planner' => '/planner',
    _ => '/',
  };
}

class TasksWidgetSnapshot {
  const TasksWidgetSnapshot({
    required this.totalActiveCount,
    required this.overdueCount,
    required this.items,
  });

  final int totalActiveCount;
  final int overdueCount;
  final List<TasksWidgetItem> items;

  factory TasksWidgetSnapshot.fromTasks(
    List<PlannerTask> tasks, {
    required DateTime now,
    OrganizationCatalog? catalog,
    int maxItems = 12,
  }) {
    final active = tasks.where((task) => !task.isCompleted).toList()
      ..sort((a, b) {
        final aDue = a.dueAt;
        final bDue = b.dueAt;
        if (aDue != null && bDue != null) {
          final cmp = aDue.compareTo(bDue);
          if (cmp != 0) return cmp;
        } else if (aDue != null || bDue != null) {
          return aDue != null ? -1 : 1;
        }
        final priority = b.priority.index.compareTo(a.priority.index);
        if (priority != 0) return priority;
        return a.id.compareTo(b.id);
      });

    final overdueCount = active
        .where((task) => task.dueAt != null && task.dueAt!.isBefore(now))
        .length;

    final items = active
        .take(maxItems)
        .map(
          (task) => TasksWidgetItem(
            title: task.title,
            dueEpochMs: task.dueAt?.millisecondsSinceEpoch,
            priority: task.priority.label,
            subject: catalog?.nameOf(OrganizationKind.subject, task.subjectId),
          ),
        )
        .toList(growable: false);

    return TasksWidgetSnapshot(
      totalActiveCount: active.length,
      overdueCount: overdueCount,
      items: items,
    );
  }

  Map<String, Object?> toJson() => {
    'totalActiveCount': totalActiveCount,
    'overdueCount': overdueCount,
    'items': [for (final item in items) item.toJson()],
  };

  String toJsonString() => jsonEncode(toJson());
}

class TasksWidgetItem {
  const TasksWidgetItem({
    required this.title,
    this.dueEpochMs,
    required this.priority,
    this.subject,
  });

  final String title;
  final int? dueEpochMs;
  final String priority;
  final String? subject;

  Map<String, Object?> toJson() => {
    'title': title,
    'dueEpochMs': dueEpochMs,
    'priority': priority,
    'subject': subject,
  };
}

class ScheduleWidgetSnapshot {
  const ScheduleWidgetSnapshot({required this.days});

  final Map<int, List<ScheduleWidgetItem>> days;

  factory ScheduleWidgetSnapshot.fromSchedules(
    List<ClassScheduleEntry> schedules,
  ) {
    final grouped = <int, List<ClassScheduleEntry>>{};
    for (final entry in schedules) {
      (grouped[entry.day.isoDay] ??= []).add(entry);
    }
    final mapped = <int, List<ScheduleWidgetItem>>{};
    for (final entry in grouped.entries) {
      final sorted = entry.value.toList()
        ..sort((a, b) {
          final start = a.startMinutes.compareTo(b.startMinutes);
          if (start != 0) return start;
          final end = a.endMinutes.compareTo(b.endMinutes);
          if (end != 0) return end;
          return a.subjectName.toLowerCase().compareTo(
            b.subjectName.toLowerCase(),
          );
        });
      mapped[entry.key] = [
        for (final item in sorted)
          ScheduleWidgetItem(
            subject: item.subjectName,
            startMinutes: item.startMinutes,
            endMinutes: item.endMinutes,
            location: item.location,
          ),
      ];
    }
    return ScheduleWidgetSnapshot(days: Map.unmodifiable(mapped));
  }

  Map<String, Object?> toJson() => {
    'days': {
      for (final entry in days.entries)
        '${entry.key}': [for (final item in entry.value) item.toJson()],
    },
  };

  String toJsonString() => jsonEncode(toJson());
}

class ScheduleWidgetItem {
  const ScheduleWidgetItem({
    required this.subject,
    required this.startMinutes,
    required this.endMinutes,
    this.location = '',
  });

  final String subject;
  final int startMinutes;
  final int endMinutes;
  final String location;

  Map<String, Object?> toJson() => {
    'subject': subject,
    'startMinutes': startMinutes,
    'endMinutes': endMinutes,
    'location': location,
  };
}

abstract class HomeWidgetUpdater {
  Future<void> updateWidgets({
    required List<PlannerTask> tasks,
    required List<ClassScheduleEntry> schedules,
    OrganizationCatalog? catalog,
  });

  Future<Uri?> initiallyLaunchedUri();

  Stream<Uri?> get widgetClicks;
}

class LocalHomeWidgetUpdater implements HomeWidgetUpdater {
  LocalHomeWidgetUpdater({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  String? _lastTasksPayload;
  String? _lastSchedulePayload;

  static bool get _isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<T?> _runPlugin<T>(Future<T?> Function() action) async {
    if (!_isSupportedPlatform) return null;
    try {
      return await action();
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } on Error {
      return null;
    }
  }

  @override
  Future<void> updateWidgets({
    required List<PlannerTask> tasks,
    required List<ClassScheduleEntry> schedules,
    OrganizationCatalog? catalog,
  }) async {
    if (!_isSupportedPlatform) return;
    final tasksJson = TasksWidgetSnapshot.fromTasks(
      tasks,
      now: _clock(),
      catalog: catalog,
    ).toJsonString();
    final scheduleJson = ScheduleWidgetSnapshot.fromSchedules(schedules)
        .toJsonString();

    if (tasksJson != _lastTasksPayload) {
      final saved = await _runPlugin(
        () => HomeWidget.saveWidgetData<String>(tasksWidgetDataKey, tasksJson),
      );
      if (saved != null) {
        _lastTasksPayload = tasksJson;
        await _runPlugin(
          () => HomeWidget.updateWidget(
            qualifiedAndroidName: tasksWidgetAndroidProvider,
          ),
        );
      }
    }

    if (scheduleJson != _lastSchedulePayload) {
      final saved = await _runPlugin(
        () => HomeWidget.saveWidgetData<String>(
          scheduleWidgetDataKey,
          scheduleJson,
        ),
      );
      if (saved != null) {
        _lastSchedulePayload = scheduleJson;
        await _runPlugin(
          () => HomeWidget.updateWidget(
            qualifiedAndroidName: scheduleWidgetAndroidProvider,
          ),
        );
      }
    }
  }

  @override
  Future<Uri?> initiallyLaunchedUri() =>
      _runPlugin(() => HomeWidget.initiallyLaunchedFromHomeWidget());

  @override
  Stream<Uri?> get widgetClicks {
    if (!_isSupportedPlatform) return const Stream.empty();
    try {
      return HomeWidget.widgetClicked.handleError((Object _) {});
    } on MissingPluginException {
      return const Stream.empty();
    } on PlatformException {
      return const Stream.empty();
    } on Error {
      return const Stream.empty();
    }
  }
}
