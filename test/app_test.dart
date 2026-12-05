import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskspace/app/app.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/ui/features/organization/view_models/organization_providers.dart';
import 'package:taskspace/ui/features/schedule/view_models/schedule_providers.dart';
import 'package:taskspace/ui/features/tasks/view_models/task_providers.dart';

import 'support/fake_home_widget_updater.dart';
import 'support/fake_reminder_scheduler.dart';
import 'support/memory_organization_repository.dart';
import 'support/memory_schedule_repository.dart';
import 'support/memory_task_repository.dart';

void main() {
  testWidgets('App starts on Home overview with 4 bottom navigation tabs', (
    tester,
  ) async {
    final scheduler = FakeReminderScheduler();
    final organization = MemoryOrganizationRepository();
    final tasks = MemoryTaskRepository();
    final schedules = MemoryScheduleRepository(organization);
    addTearDown(organization.close);
    addTearDown(tasks.close);
    addTearDown(schedules.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          scheduleRepositoryProvider.overrideWithValue(schedules),
          tasksProvider.overrideWith((ref) => Stream.value(const [])),
          schedulesProvider.overrideWith((ref) => Stream.value(const [])),
          organizationCatalogProvider.overrideWith(
            (ref) => Stream.value(const OrganizationCatalog()),
          ),
          reminderSchedulerProvider.overrideWithValue(scheduler),
        ],
        child: const TaskspaceApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Today'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Today timeline'), findsOneWidget);
    expect(find.text('View calendar'), findsOneWidget);
    expect(find.text('Upcoming'), findsNothing);
    expect(scheduler.permissionRequests, 1);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Tasks'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Tasks'), findsOneWidget);
    expect(find.byTooltip('Organize'), findsOneWidget);
    expect(find.text('No tasks yet'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Schedule'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Schedule'), findsOneWidget);
    expect(find.text('Calendar'), findsOneWidget);
    expect(find.text('Classes'), findsOneWidget);
    expect(find.text('This week'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Organization'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Home-screen widget launches and clicks navigate to matching tab',
    (tester) async {
      final updater = FakeHomeWidgetUpdater(
        initialUri: Uri.parse('taskspace://widget/tasks'),
      );
      final organization = MemoryOrganizationRepository();
      final tasks = MemoryTaskRepository();
      final schedules = MemoryScheduleRepository(organization);
      addTearDown(updater.close);
      addTearDown(organization.close);
      addTearDown(tasks.close);
      addTearDown(schedules.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskRepositoryProvider.overrideWithValue(tasks),
            scheduleRepositoryProvider.overrideWithValue(schedules),
            tasksProvider.overrideWith((ref) => Stream.value(const [])),
            schedulesProvider.overrideWith((ref) => Stream.value(const [])),
            organizationCatalogProvider.overrideWith(
              (ref) => Stream.value(const OrganizationCatalog()),
            ),
            homeWidgetUpdaterProvider.overrideWithValue(updater),
          ],
          child: const TaskspaceApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(AppBar, 'Tasks'), findsOneWidget);
      expect(updater.updates, isNotEmpty);

      updater.emitClick(Uri.parse('taskspace://widget/schedule'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Schedule'), findsOneWidget);
      expect(find.text('No classes scheduled yet'), findsOneWidget);
      expect(
        find.widgetWithText(FloatingActionButton, 'Class'),
        findsOneWidget,
      );

      updater.emitClick(Uri.parse('taskspace://widget/planner'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Schedule'), findsOneWidget);
      expect(find.text('This week'), findsOneWidget);
      expect(
        find.widgetWithText(FloatingActionButton, 'Add task'),
        findsOneWidget,
      );
    },
  );
}
