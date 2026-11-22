import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskspace/app/app.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/ui/features/schedule/view_models/schedule_providers.dart';
import 'package:taskspace/ui/features/tasks/view_models/task_providers.dart';

import 'support/fake_home_widget_updater.dart';

void main() {
  testWidgets('App starts on Home overview with bottom navigation tabs', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tasksProvider.overrideWith((ref) => Stream.value(const [])),
          schedulesProvider.overrideWith((ref) => Stream.value(const [])),
        ],
        child: const TaskspaceApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Home'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Overdue tasks'), findsOneWidget);
    expect(find.text('Today’s classes'), findsOneWidget);
    expect(find.text('Upcoming deadlines'), findsOneWidget);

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
        matching: find.text('Planner'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Planner'), findsOneWidget);
    expect(find.text('No classes scheduled for this date.'), findsOneWidget);
    expect(find.text('No tasks due on this date.'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Schedule'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Class schedule'), findsOneWidget);
    expect(find.text('No classes scheduled yet'), findsOneWidget);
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
      expect(find.widgetWithText(AppBar, 'Class schedule'), findsOneWidget);
    },
  );
}
