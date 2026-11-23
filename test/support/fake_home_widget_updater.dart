import 'dart:async';

import 'package:taskspace/data/services/home_widget_updater.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/task_organization.dart';

class FakeHomeWidgetUpdater implements HomeWidgetUpdater {
  FakeHomeWidgetUpdater({this.initialUri});

  final Uri? initialUri;
  final List<({List<PlannerTask> tasks, List<ClassScheduleEntry> schedules})>
  updates = [];
  final StreamController<Uri?> _clickController =
      StreamController<Uri?>.broadcast();

  void emitClick(Uri uri) {
    _clickController.add(uri);
  }

  Future<void> close() => _clickController.close();

  @override
  Future<Uri?> initiallyLaunchedUri() async => initialUri;

  @override
  Future<void> updateWidgets({
    required List<PlannerTask> tasks,
    required List<ClassScheduleEntry> schedules,
    OrganizationCatalog? catalog,
  }) async {
    updates.add((
      tasks: List.unmodifiable(tasks),
      schedules: List.unmodifiable(schedules),
    ));
  }

  @override
  Stream<Uri?> get widgetClicks => _clickController.stream;
}
