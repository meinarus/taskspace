import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskspace/app/app.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/app/router.dart';
import 'package:taskspace/domain/models/app_preferences.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/reminder.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/ui/features/home/view_models/home_overview_providers.dart';
import 'package:taskspace/ui/features/organization/view_models/organization_providers.dart';
import 'package:taskspace/ui/features/schedule/view_models/schedule_providers.dart';
import 'package:taskspace/ui/features/tasks/view_models/task_providers.dart';

import '../../../support/fake_reminder_scheduler.dart';
import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_preferences_repository.dart';
import '../../../support/memory_schedule_repository.dart';
import '../../../support/memory_task_repository.dart';

Future<void> launchApp(
  WidgetTester tester,
  MemoryTaskRepository repository, {
  FakeReminderScheduler? reminderScheduler,
  MemoryPreferencesRepository? preferencesRepository,
  OrganizationCatalog catalog = const OrganizationCatalog(),
}) async {
  final org = MemoryOrganizationRepository();
  final schedules = MemoryScheduleRepository(org);
  addTearDown(schedules.close);
  addTearDown(org.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        taskRepositoryProvider.overrideWithValue(repository),
        scheduleRepositoryProvider.overrideWithValue(schedules),
        schedulesProvider.overrideWith((ref) => Stream.value(const [])),
        organizationCatalogProvider.overrideWith(
          (ref) => Stream.value(catalog),
        ),
        if (reminderScheduler != null)
          reminderSchedulerProvider.overrideWithValue(reminderScheduler),
        if (preferencesRepository != null)
          preferencesRepositoryProvider.overrideWithValue(
            preferencesRepository,
          ),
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

Future<void> openFullNewTaskForm(WidgetTester tester) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(TaskspaceApp)),
  );
  container.read(routerProvider).push('/tasks/new');
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text);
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
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> enterField(WidgetTester tester, String key, String value) async {
  final field = find.byKey(ValueKey(key));
  if (field.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      field,
      key == 'task-title' ? -150 : 150,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
}

void main() {
  late MemoryTaskRepository repository;

  setUp(() {
    repository = MemoryTaskRepository();
  });
  tearDown(() async {
    await repository.close();
  });

  testWidgets(
    'Combines search, quick filters, and View & Filter sheet for manual and Brightspace tasks',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const catalog = OrganizationCatalog([
        OrganizationItem(
          id: 1,
          name: 'Biology',
          kind: OrganizationKind.subject,
        ),
        OrganizationItem(
          id: 2,
          name: 'Chemistry',
          kind: OrganizationKind.subject,
        ),
      ]);
      final pending = await repository.createTask(
        const TaskDraft(
          title: 'Cell report',
          subjectId: 1,
          priority: TaskPriority.high,
        ),
      );
      final completed = await repository.createTask(
        const TaskDraft(
          title: 'Cell notes',
          subjectId: 1,
          priority: TaskPriority.high,
        ),
      );
      await repository.setCompleted(completed, true);
      await repository.createTask(
        const TaskDraft(
          title: 'Cell outline',
          subjectId: 1,
          priority: TaskPriority.low,
        ),
      );
      await repository.createTask(
        const TaskDraft(
          title: 'Cell discussion',
          subjectId: 2,
          priority: TaskPriority.high,
        ),
      );
      await repository.syncBrightspaceCoursework('https://school.example', [
        const BrightspaceCourseworkItem(
          courseId: '30',
          courseName: 'Biology',
          itemId: '1',
          kind: BrightspaceItemKind.quiz,
          title: 'Cell quiz',
        ),
      ], DateTime(2026, 11, 25));

      await launchApp(tester, repository, catalog: catalog);
      await tester.enterText(
        find.byKey(const ValueKey('task-search-field')),
        '  CELL  ',
      );
      await tester.pumpAndSettle();
      expect(find.text('Cell quiz'), findsOneWidget);
      expect(find.text('Cell notes'), findsNothing);

      // Completed quick-filter pill shows completed tasks.
      await tester.tap(find.text('Completed'));
      await tester.pumpAndSettle();
      expect(find.text('Cell notes'), findsOneWidget);
      expect(find.text('Cell report'), findsNothing);

      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();

      // Open View & Filter bottom sheet and filter by Subject + High priority.
      await tester.tap(find.byTooltip('View and filter'));
      await tester.pumpAndSettle();
      expect(find.text('View & filter'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Biology'));
      await tester.pumpAndSettle();
      final sheetScrollable = find.byType(Scrollable).last;
      final highChip = find.widgetWithText(ChoiceChip, 'High');
      await tester.scrollUntilVisible(
        highChip,
        200,
        scrollable: sheetScrollable,
      );
      await Scrollable.ensureVisible(tester.element(highChip), alignment: 0.3);
      await tester.pumpAndSettle();
      await tester.tap(highChip);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();

      expect(find.text('Cell report'), findsOneWidget);
      expect(find.text('Cell notes'), findsNothing);
      expect(find.text('Cell outline'), findsNothing);
      expect(find.text('Cell discussion'), findsNothing);
      expect(find.text('Cell quiz'), findsNothing);

      await repository.setCompleted(pending, true);
      await tester.pumpAndSettle();
      expect(find.text('No matching tasks'), findsOneWidget);
      await tapText(tester, 'Clear filters');
      expect(find.text('No matching tasks'), findsNothing);
      expect(find.text('Cell outline'), findsOneWidget);
    },
  );

  testWidgets(
    'Quick Add sheet creates task with notes, then edits, completes, reopens, and deletes',
    (tester) async {
      await launchApp(tester, repository);
      await tester.tap(find.widgetWithText(FloatingActionButton, 'Add task'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('quick-task-title')),
        'Write proposal',
      );
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('quick-task-notes')),
        'Include diagrams.',
      );
      await tester.tap(find.byKey(const ValueKey('quick-task-submit')));
      await tester.pumpAndSettle();

      expect(find.text('Write proposal'), findsOneWidget);
      expect(repository.records.values.single.notes, 'Include diagrams.');
      expect(repository.records, hasLength(1));

      await tapText(tester, 'Write proposal');
      expect(find.text('Task details'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit task'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextFormField, 'Write proposal'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byType(TextFormField).first,
        'Revise proposal',
      );
      await tapText(tester, 'Save changes');
      expect(find.text('Revise proposal'), findsOneWidget);
      expect(repository.records.values.single.notes, 'Include diagrams.');

      await tapText(tester, 'Mark as completed');
      expect(find.text('Mark as pending'), findsOneWidget);
      expect(repository.records.values.single.isCompleted, isTrue);
      await tapText(tester, 'Mark as pending');
      expect(repository.records.values.single.isCompleted, isFalse);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Tasks'), findsOneWidget);
      expect(find.text('Revise proposal'), findsOneWidget);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(repository.records.values.single.isCompleted, isTrue);

      await tester.tap(find.text('Completed'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Revise proposal');
      await tester.tap(find.byTooltip('Delete task'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Cancel');
      expect(repository.records, hasLength(1));
      await tester.tap(find.byTooltip('Delete task'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Delete task');
      expect(find.text('No tasks yet'), findsOneWidget);
      expect(repository.records, isEmpty);
    },
  );

  testWidgets(
    'Blank titles are rejected and failed saves retain input for retry',
    (tester) async {
      await launchApp(tester, repository);
      await openFullNewTaskForm(tester);
      await tester.enterText(find.byType(TextFormField).first, '   ');
      await tapText(tester, 'Create task');
      await enterField(tester, 'task-title', '   ');
      expect(find.text('Enter a task title.'), findsOneWidget);
      expect(repository.records, isEmpty);

      await enterField(tester, 'task-title', 'Study for quiz');
      await enterField(tester, 'task-notes', 'Chapter 3');
      repository.failWrites = true;
      await tapText(tester, 'Create task');
      expect(find.text('Could not save the task. Try again.'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('task-title')),
        -150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('task-title')))
            .controller!
            .text,
        'Study for quiz',
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('task-notes')),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('task-notes')))
            .controller!
            .text,
        'Chapter 3',
      );

      repository.failWrites = false;
      await tapText(tester, 'Create task');
      expect(find.text('Task details'), findsOneWidget);
      expect(repository.records, hasLength(1));
    },
  );

  testWidgets(
    'Deadlines and priorities can be changed and a deadline removed',
    (tester) async {
      final id = await repository.createTask(
        TaskDraft(
          title: 'Read notes',
          priority: TaskPriority.high,
          dueAt: DateTime(2026, 11, 20, 9),
        ),
      );
      await launchApp(tester, repository);
      await tapText(tester, 'Read notes');
      await tester.tap(find.byTooltip('Edit task'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Remove deadline');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<TaskPriority>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Low').last);
      await tester.pumpAndSettle();
      await tapText(tester, 'Save changes');
      expect(repository.records[id]!.dueAt, isNull);
      expect(repository.records[id]!.priority, TaskPriority.low);
    },
  );

  testWidgets(
    'Creates a task with a deadline, do date, and selected priority',
    (tester) async {
      await launchApp(tester, repository);
      await openFullNewTaskForm(tester);
      await tester.enterText(
        find.byType(TextFormField).first,
        'Prepare presentation',
      );
      await tapText(tester, 'Add date');
      await tapText(tester, 'OK');
      await tapText(tester, 'Change time');
      await tapText(tester, 'OK');
      await tapText(tester, 'Set do date');
      await tapText(tester, 'OK');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<TaskPriority>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('High').last);
      await tester.pumpAndSettle();
      await tapText(tester, 'Create task');
      final task = repository.records.values.single;
      expect(task.dueAt, isNotNull);
      expect(task.doAt, isNotNull);
      expect(task.dueAt!.hour, 23);
      expect(task.dueAt!.minute, 59);
      expect(task.priority, TaskPriority.high);
      expect(find.text('No deadline'), findsNothing);
    },
  );

  testWidgets(
    'Creates a weekly task and schedules a reminder for the next occurrence',
    (tester) async {
      final scheduler = FakeReminderScheduler();
      await launchApp(tester, repository, reminderScheduler: scheduler);
      await openFullNewTaskForm(tester);
      expect(find.byKey(const ValueKey('task-repeat')), findsNothing);
      await enterField(tester, 'task-title', 'Weekly report');
      await tapText(tester, 'Add date');
      await tapText(tester, 'OK');
      await tapText(tester, 'Default (1 day before + at deadline)');
      await tapText(tester, '15 minutes before + at deadline');
      await tapText(tester, 'Does not repeat');
      await tapText(tester, 'Weekly');
      await tapText(tester, 'Create task');
      final created = repository.records.values.single;
      expect(created.repeat, TaskRepeat.weekly);
      expect(find.text('Weekly'), findsOneWidget);

      await tapText(tester, 'Mark as completed');
      final next = repository.records.values.singleWhere(
        (task) => task.id != created.id,
      );
      final due = created.dueAt!;
      expect(
        next.dueAt,
        DateTime(due.year, due.month, due.day + 7, due.hour, due.minute),
      );
      expect(next.isCompleted, isFalse);
      expect(next.reminderMinutesBefore, 15);
      expect(scheduler.syncedTasks.map((task) => task.id), [
        created.id,
        created.id,
        next.id,
      ]);
      expect(scheduler.syncedTasks[1].isCompleted, isTrue);
    },
  );

  testWidgets('Task list errors offer a retry', (tester) async {
    var attempts = 0;
    final org = MemoryOrganizationRepository();
    final tasksRepo = MemoryTaskRepository();
    final schedules = MemoryScheduleRepository(org);
    addTearDown(schedules.close);
    addTearDown(tasksRepo.close);
    addTearDown(org.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasksRepo),
          scheduleRepositoryProvider.overrideWithValue(schedules),
          schedulesProvider.overrideWith((ref) => Stream.value(const [])),
          organizationCatalogProvider.overrideWith(
            (ref) => Stream.value(const OrganizationCatalog()),
          ),
          tasksProvider.overrideWith((ref) {
            attempts++;
            return attempts == 1
                ? Stream.error(StateError('Unavailable'))
                : Stream.value(const []);
          }),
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
    expect(find.text('Could not load tasks'), findsOneWidget);
    await tapText(tester, 'Try again');
    expect(find.text('No tasks yet'), findsOneWidget);
  });

  testWidgets('Task form fits a narrow screen with large text and a keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await launchApp(tester, repository);
    await openFullNewTaskForm(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Read chapter 4');
    await tapText(tester, 'Create task');
    expect(repository.records, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Configures task reminder when deadline is set and syncs or cancels notifications',
    (tester) async {
      final scheduler = FakeReminderScheduler();
      await launchApp(tester, repository, reminderScheduler: scheduler);
      await openFullNewTaskForm(tester);

      expect(find.text('Set a deadline to enable a reminder.'), findsOneWidget);
      await enterField(tester, 'task-title', 'Submit Essay');
      await tapText(tester, 'Add date');
      await tapText(tester, 'OK');

      await tapText(tester, 'Default (1 day before + at deadline)');
      await tapText(tester, '15 minutes before + at deadline');
      await tapText(tester, 'Create task');

      expect(find.text('15 minutes before · At deadline'), findsOneWidget);
      expect(repository.records.values.single.reminderMinutesBefore, 15);
      expect(scheduler.syncedTasks, hasLength(1));

      await tapText(tester, 'Mark as completed');
      expect(scheduler.syncedTasks.last.isCompleted, isTrue);

      await tester.tap(find.byTooltip('Delete task'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Delete task');
      expect(
        scheduler.cancelledTaskIds,
        contains(scheduler.syncedTasks.first.id),
      );
    },
  );

  testWidgets(
    'Quick Add and nested pickers fit short landscape screens with many items',
    (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final catalog = OrganizationCatalog([
        for (var i = 1; i <= 12; i++) ...[
          OrganizationItem(
            id: i,
            name: 'Subject $i',
            kind: OrganizationKind.subject,
          ),
          OrganizationItem(
            id: 100 + i,
            name: 'Tag $i',
            kind: OrganizationKind.label,
          ),
        ],
      ]);

      await launchApp(tester, repository, catalog: catalog);
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Home'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Task'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Open Subject picker with 12 subjects in landscape.
      final subjectChip = find.widgetWithText(InputChip, 'Subject');
      await Scrollable.ensureVisible(tester.element(subjectChip));
      await tester.pumpAndSettle();
      await tester.tap(subjectChip);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Subject 1'));
      await tester.pumpAndSettle();

      // Open Tags picker with 12 tags in landscape.
      final tagsChip = find.widgetWithText(InputChip, 'Tags');
      await Scrollable.ensureVisible(tester.element(tagsChip));
      await tester.pumpAndSettle();
      await tester.tap(tagsChip);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.widgetWithText(FilterChip, 'Tag 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();

      // Expand Details and tap into notes without collapsing the section.
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      final notesField = find.byKey(const ValueKey('quick-task-notes'));
      await Scrollable.ensureVisible(tester.element(notesField));
      await tester.tap(notesField);
      await tester.pumpAndSettle();
      expect(notesField, findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('quick-task-title')),
        'Landscape task',
      );
      await tester.enterText(notesField, 'Stays expanded');
      final submitButton = find.byKey(const ValueKey('quick-task-submit'));
      await Scrollable.ensureVisible(tester.element(submitButton));
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(repository.records, hasLength(1));
      expect(repository.records.values.single.title, 'Landscape task');
      expect(repository.records.values.single.notes, 'Stays expanded');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Tasks Organize shortcut, bidirectional filter chips, pinned Reset, and High-only priority badges work cleanly',
    (tester) async {
      final org = MemoryOrganizationRepository();
      addTearDown(org.close);
      final bioId = await org.create(OrganizationKind.subject, 'Biology');
      final labsId = await org.create(OrganizationKind.folder, 'Labs');

      await repository.createTask(
        TaskDraft(
          title: 'Urgent Bio Exam',
          priority: TaskPriority.high,
          subjectId: bioId,
          folderId: labsId,
        ),
      );
      await repository.createTask(
        TaskDraft(
          title: 'Routine Notes',
          priority: TaskPriority.medium,
          subjectId: bioId,
        ),
      );

      final schedules = MemoryScheduleRepository(org);
      addTearDown(schedules.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskRepositoryProvider.overrideWithValue(repository),
            organizationRepositoryProvider.overrideWithValue(org),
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

      // High-only priority badges on task list tiles.
      expect(find.text('High'), findsOneWidget);
      expect(find.text('Medium'), findsNothing);

      // AppBar Organize button opens Organization screen directly.
      await tester.tap(find.byTooltip('Organize'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Organization'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      // Apply sheet filters (Subject = Biology, Priority = Medium, Group by = None),
      // verify active removable chips + pinned Reset preserving Group by = None.
      await tester.tap(find.byTooltip('View and filter'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'None'));
      await tester.scrollUntilVisible(
        find.widgetWithText(ChoiceChip, 'Medium'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'Biology'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Medium'));
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();

      expect(find.text('Routine Notes'), findsOneWidget);
      expect(find.text('Urgent Bio Exam'), findsNothing);
      expect(find.widgetWithText(InputChip, 'Biology'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Medium'), findsOneWidget);

      // Tapping High Priority quick chip clears conflicting Medium priority filter.
      await tester.tap(find.widgetWithText(ChoiceChip, 'High Priority'));
      await tester.pumpAndSettle();
      expect(find.text('Urgent Bio Exam'), findsOneWidget);
      expect(find.text('Routine Notes'), findsNothing);
      expect(find.widgetWithText(InputChip, 'Medium'), findsNothing);
      expect(find.widgetWithText(InputChip, 'Biology'), findsOneWidget);

      // Deleting filtered subject from catalog prunes stale filter automatically.
      await org.delete(OrganizationKind.subject, bioId);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(InputChip, 'Biology'), findsNothing);

      // Sticky Cancel on TaskFormScreen works cleanly.
      await openFullNewTaskForm(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Tasks'), findsOneWidget);
    },
  );

  testWidgets(
    'Editing a muted task avoids dropdown crashes and preserves Off across the full remove-deadline cycle',
    (tester) async {
      final scheduler = FakeReminderScheduler();
      final futureDue = DateTime.now().add(const Duration(days: 3));
      final id = await repository.createTask(
        TaskDraft(
          title: 'Muted Essay',
          dueAt: futureDue,
          reminderMinutesBefore: reminderMutedSentinel,
        ),
      );

      await launchApp(tester, repository, reminderScheduler: scheduler);
      await tapText(tester, 'Muted Essay');
      expect(find.text('Off'), findsOneWidget);

      // Open Edit form -> muted (-1) displays 'Off' cleanly with zero duplicate-value crash.
      await tester.tap(find.byTooltip('Edit task'));
      await tester.pumpAndSettle();
      expect(find.text('Off'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Remove deadline -> save -> reminder stays muted (-1) in storage.
      await tapText(tester, 'Remove deadline');
      await tapText(tester, 'Save changes');
      expect(repository.records[id]!.dueAt, isNull);
      expect(
        repository.records[id]!.reminderMinutesBefore,
        reminderMutedSentinel,
      );

      // Reopen Edit form -> re-add deadline -> save -> reminder STILL stays Off (-1)!
      await tester.tap(find.byTooltip('Edit task'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Add date');
      await tapText(tester, 'OK');
      await tapText(tester, 'Save changes');
      expect(repository.records[id]!.dueAt, isNotNull);
      expect(
        repository.records[id]!.reminderMinutesBefore,
        reminderMutedSentinel,
      );
      expect(find.text('Off'), findsOneWidget);
    },
  );

  testWidgets(
    'TaskDetailScreen displays default, off, custom, and Settings-paused reminder states accurately',
    (tester) async {
      final prefs = MemoryPreferencesRepository();
      addTearDown(prefs.close);
      final futureDue = DateTime.now().add(const Duration(days: 4));
      await repository.createTask(
        TaskDraft(title: 'Default Deadline Task', dueAt: futureDue),
      );
      await launchApp(tester, repository, preferencesRepository: prefs);

      // TaskListTile stays uncluttered (no '1 day before' badge for default tasks).
      expect(find.text('1 day before'), findsNothing);

      // TaskDetailScreen shows '1 day before (default) · At deadline' when early alert is still ahead.
      await tapText(tester, 'Default Deadline Task');
      expect(find.text('1 day before (default) · At deadline'), findsOneWidget);

      // Default early reminder set to None -> shows 'At deadline (default)'.
      await prefs.save(
        AppPreferences.defaults.copyWith(clearDefaultTaskReminder: true),
      );
      await tester.pumpAndSettle();
      expect(find.text('At deadline (default)'), findsOneWidget);

      // Pause Task reminders in Settings -> shows 'Off (reminders paused in Settings)'.
      await prefs.save(
        AppPreferences.defaults.copyWith(taskRemindersEnabled: false),
      );
      await tester.pumpAndSettle();
      expect(find.text('Off (reminders paused in Settings)'), findsOneWidget);

      // Short-deadline task (due in 5h, early 1-day window passed) honestly shows 'At deadline'.
      await prefs.save(AppPreferences.defaults);
      final shortTaskId = await repository.createTask(
        TaskDraft(
          title: 'Five Hour Task',
          dueAt: DateTime.now().add(const Duration(hours: 5)),
        ),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(TaskspaceApp)),
      );
      container.read(routerProvider).push('/tasks/$shortTaskId');
      await tester.pumpAndSettle();
      expect(find.text('At deadline'), findsOneWidget);
    },
  );

  testWidgets(
    'TaskQuickAddSheet distinguishes dismissing the reminder picker from choosing Default or Off',
    (tester) async {
      await launchApp(tester, repository);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      // Add a due date via Quick Add sheet (date picker followed by time picker).
      await tester.tap(find.text('Due date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Reminder chip starts unselected as 'Reminder' (using default).
      expect(find.text('Reminder'), findsOneWidget);

      // Open Reminder picker and select 'Off'.
      await tester.ensureVisible(find.text('Reminder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reminder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Off'));
      await tester.pumpAndSettle();
      expect(find.text('Reminder: Off'), findsOneWidget);

      // Open Reminder picker again and dismiss without selecting -> keeps 'Reminder: Off'.
      await tester.ensureVisible(find.text('Reminder: Off'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reminder: Off'));
      await tester.pumpAndSettle();
      Navigator.of(
        tester.element(find.text('Default (1 day before + at deadline)')),
      ).pop();
      await tester.pumpAndSettle();
      expect(find.text('Reminder: Off'), findsOneWidget);

      // Save task -> persisted with reminderMutedSentinel (-1).
      await tester.enterText(
        find.byKey(const ValueKey('quick-task-title')),
        'Quick Muted Task',
      );
      await tester.tap(find.byKey(const ValueKey('quick-task-submit')));
      await tester.pumpAndSettle();
      expect(
        repository.records.values.single.reminderMinutesBefore,
        reminderMutedSentinel,
      );
    },
  );

  testWidgets(
    'Undo snackbar still appears after the completed task row unmounts and Undo restores it',
    (tester) async {
      final scheduler = _ControlledReminderScheduler();
      final taskId = await repository.createTask(
        TaskDraft(
          title: 'Solo Task',
          dueAt: DateTime.now().add(const Duration(days: 2)),
        ),
      );
      await launchApp(tester, repository, reminderScheduler: scheduler);

      // Pause reminder reconciliation until after the completed row has unmounted.
      scheduler.syncStarted = Completer<void>();
      scheduler.allowSyncFinish = Completer<void>();

      await tester.tap(find.byType(Checkbox).first);
      await scheduler.syncStarted!.future;
      await tester.pumpAndSettle();

      // The only active task row is now unmounted from the All filter list.
      expect(find.text('Solo Task'), findsNothing);
      expect(find.text('Everything is done here.'), findsOneWidget);

      // Release reminder reconciliation -> Undo snackbar must still show.
      scheduler.allowSyncFinish!.complete();
      scheduler.syncStarted = null;
      scheduler.allowSyncFinish = null;
      await tester.pumpAndSettle();

      expect(find.text('Completed "Solo Task"'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      // Tapping Undo after the originating TaskListTile was disposed restores it.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(repository.records[taskId]?.isCompleted, isFalse);
      expect(find.text('Solo Task'), findsOneWidget);
      expect(find.text('Completed "Solo Task"'), findsNothing);
    },
  );

  testWidgets(
    'Reopening the only completed task shows Undo and Undo completes it again',
    (tester) async {
      final taskId = await repository.createTask(
        const TaskDraft(title: 'Finished Task'),
      );
      await repository.setCompleted(taskId, true);
      await launchApp(tester, repository);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Completed'));
      await tester.pumpAndSettle();
      expect(find.text('Finished Task'), findsOneWidget);

      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();

      expect(find.text('Finished Task'), findsNothing);
      expect(find.text('Reopened "Finished Task"'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(repository.records[taskId]?.isCompleted, isTrue);
      expect(find.text('Finished Task'), findsOneWidget);
    },
  );

  testWidgets(
    'Task Details shows Undo even if reminder sync fails, and Undo surfaces error if task was deleted',
    (tester) async {
      final scheduler = _ControlledReminderScheduler()..throwOnSync = true;
      final taskId = await repository.createTask(
        TaskDraft(
          title: 'Detail Undo Task',
          dueAt: DateTime.now().add(const Duration(days: 1)),
        ),
      );
      await launchApp(tester, repository, reminderScheduler: scheduler);

      await tester.tap(find.text('Detail Undo Task'));
      await tester.pumpAndSettle();
      expect(find.text('Mark as completed'), findsOneWidget);

      // Even though reminder cancellation throws, the committed write succeeds and shows Undo.
      await tester.tap(find.text('Mark as completed'));
      await tester.pumpAndSettle();

      expect(repository.records[taskId]?.isCompleted, isTrue);
      expect(find.text('Mark as pending'), findsOneWidget);
      expect(find.text('Completed "Detail Undo Task"'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(repository.records[taskId]?.isCompleted, isFalse);
      expect(find.text('Mark as completed'), findsOneWidget);

      // Complete again, delete the task externally, then tap Undo -> clean error toast.
      scheduler.throwOnSync = false;
      await tester.tap(find.text('Mark as completed'));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsOneWidget);

      await repository.deleteTask(taskId);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.text('Could not undo the task update. Try again.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Home timeline task completion stays alive without watched TaskListTile and supports Undo',
    (tester) async {
      final now = DateTime(2026, 12, 9, 10, 0);
      final org = MemoryOrganizationRepository();
      final schedules = MemoryScheduleRepository(org);
      addTearDown(schedules.close);
      addTearDown(org.close);

      final taskId = await repository.createTask(
        TaskDraft(title: 'Today Quiz', dueAt: DateTime(2026, 12, 9, 15, 0)),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeClockProvider.overrideWithValue(() => now),
            taskRepositoryProvider.overrideWithValue(repository),
            scheduleRepositoryProvider.overrideWithValue(schedules),
            schedulesProvider.overrideWith((ref) => Stream.value(const [])),
            organizationCatalogProvider.overrideWith(
              (ref) => Stream.value(const OrganizationCatalog()),
            ),
            reminderSchedulerProvider.overrideWithValue(
              FakeReminderScheduler(),
            ),
          ],
          child: const TaskspaceApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Today Quiz'), findsOneWidget);
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();

      expect(repository.records[taskId]?.isCompleted, isTrue);
      expect(find.text('Completed "Today Quiz"'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(repository.records[taskId]?.isCompleted, isFalse);
      expect(find.text('Today Quiz'), findsOneWidget);
    },
  );
}

class _ControlledReminderScheduler extends FakeReminderScheduler {
  Completer<void>? syncStarted;
  Completer<void>? allowSyncFinish;
  bool throwOnSync = false;

  @override
  Future<void> syncTaskReminder(
    PlannerTask task, {
    int? defaultMinutesBefore,
  }) async {
    if (throwOnSync) {
      throw StateError('Simulated reminder sync failure');
    }
    if (syncStarted != null && !syncStarted!.isCompleted) {
      syncStarted!.complete();
    }
    if (allowSyncFinish != null) {
      await allowSyncFinish!.future;
    }
    await super.syncTaskReminder(
      task,
      defaultMinutesBefore: defaultMinutesBefore,
    );
  }
}
