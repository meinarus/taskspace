import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskspace/app/app.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/app/router.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/ui/features/organization/view_models/organization_providers.dart';
import 'package:taskspace/ui/features/schedule/view_models/schedule_providers.dart';

import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_schedule_repository.dart';
import '../../../support/memory_task_repository.dart';

Future<void> showTarget(WidgetTester tester, Finder finder) async {
  await tester.pumpAndSettle();
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text);
  await showTarget(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> selectGroup(
  WidgetTester tester,
  OrganizationKind kind,
  int? currentId,
  String name,
) async {
  final finder = find.byKey(ValueKey((kind, currentId)));
  await showTarget(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

Future<void> openNewTaskForm(WidgetTester tester) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(TaskspaceApp)),
  );
  container.read(routerProvider).push('/tasks/new');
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
        matching: find.text('Tasks'),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Long names remain usable on a narrow screen with large text and a dark theme',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final subject = await organization.create(
        OrganizationKind.subject,
        'Introduction to Software Engineering and Application Development',
      );
      final labelName =
          'Reading notes and preparing our final presentation together';
      final label = await organization.create(
        OrganizationKind.label,
        labelName,
      );
      await tasks.createTask(
        TaskDraft(
          title: 'Read the course material',
          subjectId: subject,
          labelIds: [label],
        ),
      );
      await launch(tester);
      expect(tester.takeException(), isNull);
      await tapText(tester, 'Read the course material');
      await tester.tap(find.byTooltip('Edit task'));
      await tester.pumpAndSettle();
      await tapText(tester, labelName);
      await tapText(tester, 'Save changes');
      expect(tasks.records.values.single.subjectId, subject);
      expect(tasks.records.values.single.labelIds, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Assigns a subject folder and multiple tags then clears them when editing',
    (tester) async {
      final subject = await organization.create(
        OrganizationKind.subject,
        'Math',
      );
      final folder = await organization.create(
        OrganizationKind.folder,
        'School',
      );
      final first = await organization.create(OrganizationKind.label, 'Review');
      final second = await organization.create(
        OrganizationKind.label,
        'Project',
      );
      await launch(tester);
      await openNewTaskForm(tester);
      await tester.enterText(
        find.byKey(const ValueKey('task-title')),
        'Read the handout',
      );
      await selectGroup(tester, OrganizationKind.subject, null, 'Math');
      await selectGroup(tester, OrganizationKind.folder, null, 'School');
      await tapText(tester, 'Review');
      await tapText(tester, 'Project');
      await tapText(tester, 'Create task');
      var task = tasks.records.values.single;
      expect(task.subjectId, subject);
      expect(task.folderId, folder);
      expect(task.labelIds, unorderedEquals([first, second]));
      await showTarget(tester, find.text('Math'));
      expect(find.text('Math'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit task'));
      await tester.pumpAndSettle();
      await selectGroup(
        tester,
        OrganizationKind.subject,
        subject,
        'No subject',
      );
      await selectGroup(tester, OrganizationKind.folder, folder, 'No folder');
      await tapText(tester, 'Review');
      await tapText(tester, 'Project');
      await tapText(tester, 'Save changes');
      task = tasks.records.values.single;
      expect(task.subjectId, isNull);
      expect(task.folderId, isNull);
      expect(task.labelIds, isEmpty);
      expect(task.title, 'Read the handout');
    },
  );

  testWidgets(
    'Group view includes only matching tasks and preselects new task assignment',
    (tester) async {
      final subject = await organization.create(
        OrganizationKind.subject,
        'Biology',
      );
      await tasks.createTask(
        TaskDraft(title: 'Study cells', subjectId: subject),
      );
      await tasks.createTask(const TaskDraft(title: 'Personal task'));
      await launch(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Settings'),
        ),
      );
      await tester.pumpAndSettle();
      await tapText(tester, 'Subjects, folders & tags');
      await tapText(tester, 'Biology');
      expect(find.text('Study cells'), findsOneWidget);
      expect(find.text('Personal task'), findsNothing);
      await tester.tap(find.widgetWithText(FloatingActionButton, 'Add task'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('quick-task-title')),
        'Read about plants',
      );
      await tester.tap(find.byKey(const ValueKey('quick-task-submit')));
      await tester.pumpAndSettle();
      expect(tasks.records.values.last.subjectId, subject);
    },
  );

  testWidgets(
    'Inline creation and group deletion preserve unsaved task input',
    (tester) async {
      await launch(tester);
      await openNewTaskForm(tester);
      await tester.enterText(
        find.byKey(const ValueKey('task-title')),
        'Keep this draft',
      );
      await tapText(tester, 'New subject');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'Physics',
      );
      await tapText(tester, 'Save');
      final subject = organization.catalog
          .ofKind(OrganizationKind.subject)
          .single
          .id;
      await selectGroup(tester, OrganizationKind.subject, null, 'Physics');
      await tapText(tester, 'Manage organization');
      await tester.tap(find.byTooltip('Delete Physics'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Delete');
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(
        organization.catalog.nameOf(OrganizationKind.subject, subject),
        isNull,
      );
      await tapText(tester, 'Create task');
      expect(tasks.records.values.single.title, 'Keep this draft');
      expect(tasks.records.values.single.subjectId, isNull);
    },
  );

  testWidgets(
    'Failed catalog loading blocks save and can be retried without losing input',
    (tester) async {
      var attempts = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskRepositoryProvider.overrideWithValue(tasks),
            scheduleRepositoryProvider.overrideWithValue(schedules),
            schedulesProvider.overrideWith((ref) => Stream.value(const [])),
            organizationCatalogProvider.overrideWith((ref) {
              attempts++;
              return attempts == 1
                  ? Stream.error(StateError('Unavailable'))
                  : Stream.value(const OrganizationCatalog());
            }),
          ],
          child: const TaskspaceApp(),
        ),
      );
      await tester.pumpAndSettle();
      await openNewTaskForm(tester);
      await tester.enterText(
        find.byKey(const ValueKey('task-title')),
        'Keep this title',
      );
      await showTarget(tester, find.text('Create task'));
      expect(
        tester
            .widget<FilledButton>(
              find.ancestor(
                of: find.text('Create task'),
                matching: find.byWidgetPredicate(
                  (widget) => widget is FilledButton,
                ),
              ),
            )
            .onPressed,
        isNull,
      );
      await tapText(tester, 'Try again');
      await tapText(tester, 'Create task');
      expect(tasks.records.values.single.title, 'Keep this title');
    },
  );
}
