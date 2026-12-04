import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskspace/app/app.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/ui/features/schedule/view_models/schedule_providers.dart';

import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_schedule_repository.dart';
import '../../../support/memory_task_repository.dart';

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  late MemoryOrganizationRepository organization;
  late MemoryTaskRepository tasks;
  late MemoryScheduleRepository schedules;
  setUp(() {
    organization = MemoryOrganizationRepository();
    tasks = MemoryTaskRepository();
    schedules = MemoryScheduleRepository(organization);
  });
  tearDown(() async {
    await schedules.close();
    await organization.close();
    await tasks.close();
  });

  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          organizationRepositoryProvider.overrideWithValue(organization),
          scheduleRepositoryProvider.overrideWithValue(schedules),
          schedulesProvider.overrideWith((ref) => Stream.value(const [])),
        ],
        child: const TaskspaceApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Subjects, folders & tags'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Creates subjects folders and labels and renames and deletes a group',
    (tester) async {
      await launch(tester);
      for (final kind in OrganizationKind.values) {
        if (kind != OrganizationKind.subject) {
          await tapText(tester, kind.heading);
        }
        await tapText(tester, 'New ${kind.singular}');
        await tester.enterText(
          find.byType(TextFormField),
          '${kind.singular} name',
        );
        await tapText(tester, 'Save');
        expect(find.text('${kind.singular} name'), findsOneWidget);
        await tester.tap(find.byTooltip('Rename ${kind.singular} name'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField),
          '${kind.singular} renamed',
        );
        await tapText(tester, 'Save');
        expect(find.text('${kind.singular} renamed'), findsOneWidget);
        await tester.tap(find.byTooltip('Delete ${kind.singular} renamed'));
        await tester.pumpAndSettle();
        await tapText(tester, 'Cancel');
        expect(organization.catalog.ofKind(kind), hasLength(1));
        await tester.tap(find.byTooltip('Delete ${kind.singular} renamed'));
        await tester.pumpAndSettle();
        await tapText(tester, 'Delete');
        expect(organization.catalog.ofKind(kind), isEmpty);
      }
    },
  );

  testWidgets(
    'Validates names and retains input after a duplicate or storage error',
    (tester) async {
      await organization.create(OrganizationKind.subject, 'Math');
      await launch(tester);
      await tapText(tester, 'New subject');
      await tapText(tester, 'Save');
      expect(find.text('Enter a name.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'math');
      await tapText(tester, 'Save');
      expect(
        find.text('A subject with this name already exists.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextFormField), 'Physics');
      organization.failWrites = true;
      await tapText(tester, 'Save');
      expect(find.text('Could not save changes. Try again.'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Physics'), findsOneWidget);
      organization.failWrites = false;
      await tapText(tester, 'Save');
      expect(
        organization.catalog.ofKind(OrganizationKind.subject),
        hasLength(2),
      );
    },
  );
}
