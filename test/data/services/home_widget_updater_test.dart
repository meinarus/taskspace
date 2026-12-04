import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/data/services/home_widget_updater.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/task_organization.dart';

void main() {
  test('TasksWidgetSnapshot filters completed tasks, orders by deadline, and counts overdue', () {
    final now = DateTime(2026, 11, 23, 10, 0);
    final created = DateTime(2026, 11, 1);
    const catalog = OrganizationCatalog([
      OrganizationItem(id: 10, kind: OrganizationKind.subject, name: 'English'),
    ]);
    final snapshot = TasksWidgetSnapshot.fromTasks(
      [
        PlannerTask(
          id: 1,
          title: 'Completed task',
          notes: '',
          dueAt: DateTime(2026, 11, 20, 9, 0),
          priority: TaskPriority.high,
          isCompleted: true,
          createdAt: created,
          updatedAt: created,
          completedAt: created,
        ),
        PlannerTask(
          id: 2,
          title: 'Undated High',
          notes: '',
          dueAt: null,
          priority: TaskPriority.high,
          isCompleted: false,
          createdAt: created,
          updatedAt: created,
          completedAt: null,
        ),
        PlannerTask(
          id: 3,
          title: 'Upcoming Essay',
          notes: '',
          dueAt: DateTime(2026, 11, 25, 23, 59),
          priority: TaskPriority.medium,
          isCompleted: false,
          createdAt: created,
          updatedAt: created,
          completedAt: null,
          subjectId: 10,
        ),
        PlannerTask(
          id: 4,
          title: 'Overdue Lab',
          notes: '',
          dueAt: DateTime(2026, 11, 22, 23, 59),
          priority: TaskPriority.low,
          isCompleted: false,
          createdAt: created,
          updatedAt: created,
          completedAt: null,
        ),
      ],
      now: now,
      catalog: catalog,
    );

    expect(snapshot.totalActiveCount, 3);
    expect(snapshot.overdueCount, 1);
    expect(snapshot.items.map((item) => item.title), [
      'Overdue Lab',
      'Upcoming Essay',
      'Undated High',
    ]);
    expect(snapshot.items[1].subject, 'English');

    final decoded = jsonDecode(snapshot.toJsonString()) as Map<String, dynamic>;
    expect(decoded['totalActiveCount'], 3);
    expect(decoded['overdueCount'], 1);
    expect((decoded['items'] as List).length, 3);
  });

  test('TasksWidgetSnapshot includes up to 30 active tasks by default for scrollable widgets', () {
    final now = DateTime(2026, 11, 23, 10, 0);
    final created = DateTime(2026, 11, 1);
    final tasks = List.generate(
      35,
      (index) => PlannerTask(
        id: index + 1,
        title: 'Task ${index + 1}',
        notes: '',
        dueAt: now.add(Duration(hours: index + 1)),
        priority: TaskPriority.medium,
        isCompleted: false,
        createdAt: created,
        updatedAt: created,
        completedAt: null,
      ),
    );

    final snapshot = TasksWidgetSnapshot.fromTasks(tasks, now: now);

    expect(snapshot.totalActiveCount, 35);
    expect(snapshot.items.length, 30);
    expect(snapshot.items.first.title, 'Task 1');
    expect(snapshot.items.last.title, 'Task 30');
  });

  test('ScheduleWidgetSnapshot groups weekly classes by ISO weekday and sorts by time', () {
    final created = DateTime(2026, 11, 1);
    final snapshot = ScheduleWidgetSnapshot.fromSchedules([
      ClassScheduleEntry(
        id: 1,
        subjectId: 1,
        subjectName: 'Algorithms',
        day: Weekday.monday,
        startMinutes: 13 * 60,
        endMinutes: 14 * 60 + 30,
        location: 'Room 402',
        createdAt: created,
        updatedAt: created,
      ),
      ClassScheduleEntry(
        id: 2,
        subjectId: 2,
        subjectName: 'Calculus',
        day: Weekday.monday,
        startMinutes: 9 * 60,
        endMinutes: 10 * 60,
        location: 'Room 101',
        createdAt: created,
        updatedAt: created,
      ),
      ClassScheduleEntry(
        id: 3,
        subjectId: 3,
        subjectName: 'Ethics',
        day: Weekday.wednesday,
        startMinutes: 11 * 60,
        endMinutes: 12 * 60,
        location: '',
        createdAt: created,
        updatedAt: created,
      ),
    ]);

    expect(snapshot.days[1]!.map((item) => item.subject), [
      'Calculus',
      'Algorithms',
    ]);
    expect(snapshot.days[3]!.single.subject, 'Ethics');
    final decoded = jsonDecode(snapshot.toJsonString()) as Map<String, dynamic>;
    final days = decoded['days'] as Map<String, dynamic>;
    expect(days.keys, containsAll(['1', '3']));
  });

  test('routePathFromWidgetUri maps Taskspace widget deep links safely', () {
    expect(
      routePathFromWidgetUri(Uri.parse('taskspace://widget/tasks')),
      '/tasks',
    );
    expect(
      routePathFromWidgetUri(Uri.parse('taskspace://widget/schedule')),
      '/schedule',
    );
    expect(
      routePathFromWidgetUri(Uri.parse('taskspace://widget/planner')),
      '/planner',
    );
    expect(routePathFromWidgetUri(Uri.parse('taskspace://widget')), '/');
    expect(routePathFromWidgetUri(Uri.parse('https://example.com')), isNull);
    expect(routePathFromWidgetUri(null), isNull);
  });

  testWidgets(
    'LocalHomeWidgetUpdater degrades cleanly without native bindings',
    (tester) async {
      await tester.runAsync(() async {
        final updater = LocalHomeWidgetUpdater();
        await updater.updateWidgets(tasks: const [], schedules: const []);
        expect(await updater.initiallyLaunchedUri(), isNull);
        expect(updater.widgetClicks, isA<Stream<Uri?>>());
      });
    },
  );
}
