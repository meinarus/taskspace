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

void main() {
  testWidgets('App starts on Home overview with 4 bottom navigation tabs', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tasksProvider.overrideWith((ref) => Stream.value(const [])),
          schedulesProvider.overrideWith((ref) => Stream.value(const [])),
          organizationCatalogProvider.overrideWith(
            (ref) => Stream.value(const OrganizationCatalog()),
          ),
        ],
        child: const TaskspaceApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Today'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Today timeline'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Tasks'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Tasks'), findsOneWidget);
    expect(find.text('No tasks yet'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Schedule'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Schedule'), findsOneWidget);
    expect(find.text('Nothing scheduled'), findsOneWidget);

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
      addTearDown(updater.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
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
    },
  );
}
