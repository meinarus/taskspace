import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskspace/app/app.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/data/repositories/brightspace_repository.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/ui/features/home/view_models/home_overview_providers.dart';
import 'package:taskspace/ui/features/planner/view_models/planner_providers.dart';

import '../../../support/brightspace_fakes.dart';
import '../../../support/fake_reminder_scheduler.dart';
import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_schedule_repository.dart';
import '../../../support/memory_task_repository.dart';

void main() {
  group('PlannerSnapshot and calendar helpers', () {
    test('monthCalendarDays aligns weeks from Monday to Sunday', () {
      final nov2026 = monthCalendarDays(DateTime(2026, 11, 1));
      expect(nov2026.length % 7, 0);
      expect(nov2026.first, DateTime(2026, 10, 26)); // Monday before Nov 1
      expect(nov2026.last, DateTime(2026, 12, 6)); // Sunday after Nov 30
      expect(startOfWeek(DateTime(2026, 11, 22)), DateTime(2026, 11, 16));
      expect(startOfWeek(DateTime(2026, 11, 23)), DateTime(2026, 11, 23));
    });

    test('groups classes and tasks by date with expected ordering', () {
      final now = DateTime(2026, 11, 23, 10, 0); // Monday
      final created = DateTime(2026, 11, 1);
      final tasks = [
        PlannerTask(
          id: 1,
          title: 'Undated',
          notes: '',
          dueAt: null,
          priority: TaskPriority.high,
          isCompleted: false,
          createdAt: created,
          updatedAt: created,
          completedAt: null,
        ),
        PlannerTask(
          id: 2,
          title: 'Done morning',
          notes: '',
          dueAt: DateTime(2026, 11, 23, 8, 0),
          priority: TaskPriority.high,
          isCompleted: true,
          createdAt: created,
          updatedAt: created,
          completedAt: created,
        ),
        PlannerTask(
          id: 3,
          title: 'Overdue open',
          notes: '',
          dueAt: DateTime(2026, 11, 23, 9, 0),
          priority: TaskPriority.low,
          isCompleted: false,
          createdAt: created,
          updatedAt: created,
          completedAt: null,
        ),
        PlannerTask(
          id: 4,
          title: 'Afternoon open',
          notes: '',
          dueAt: DateTime(2026, 11, 23, 15, 0),
          priority: TaskPriority.medium,
          isCompleted: false,
          createdAt: created,
          updatedAt: created,
          completedAt: null,
        ),
        PlannerTask(
          id: 5,
          title: 'Wednesday assignment',
          notes: '',
          dueAt: DateTime(2026, 11, 25, 23, 59),
          priority: TaskPriority.high,
          isCompleted: false,
          createdAt: created,
          updatedAt: created,
          completedAt: null,
        ),
      ];
      final schedules = [
        ClassScheduleEntry(
          id: 10,
          subjectId: 1,
          subjectName: 'Algorithms',
          day: Weekday.monday,
          startMinutes: 13 * 60,
          endMinutes: 14 * 60,
          location: 'Room 201',
          createdAt: created,
          updatedAt: created,
        ),
        ClassScheduleEntry(
          id: 11,
          subjectId: 2,
          subjectName: 'Calculus',
          day: Weekday.monday,
          startMinutes: 9 * 60,
          endMinutes: 10 * 60,
          location: 'Room 101',
          createdAt: created,
          updatedAt: created,
        ),
      ];

      final snapshot = PlannerSnapshot(
        now: now,
        tasks: tasks,
        schedules: schedules,
      );

      final monday = snapshot.dayAgenda(DateTime(2026, 11, 23));
      expect(monday.isToday, isTrue);
      expect(monday.classes.map((c) => c.subjectName), [
        'Calculus',
        'Algorithms',
      ]);
      expect(monday.tasks.map((t) => t.title), [
        'Overdue open',
        'Afternoon open',
        'Done morning',
      ]);

      final mondayMarkers = snapshot.markersFor(DateTime(2026, 11, 23));
      expect(mondayMarkers.hasClasses, isTrue);
      expect(mondayMarkers.hasIncompleteTask, isTrue);
      expect(mondayMarkers.hasUpcomingIncompleteTask, isTrue);
      expect(mondayMarkers.hasOverdueTask, isTrue);
      expect(mondayMarkers.hasCompletedTask, isTrue);

      final week = snapshot.weekAgenda(DateTime(2026, 11, 25));
      expect(week, hasLength(7));
      expect(week.first.date, DateTime(2026, 11, 23));
      expect(week[2].tasks.map((t) => t.title), ['Wednesday assignment']);
      expect(week.last.date, DateTime(2026, 11, 29));
      expect(week.last.isEmpty, isTrue);
    });

    test('keeps overdue marker strictly on deadline date and shows planned marker on future Do date', () {
      final now = DateTime(2026, 11, 23, 10, 0);
      final created = DateTime(2026, 11, 1);
      final overdueWithFutureDo = PlannerTask(
        id: 1,
        title: 'Finish Lab Report',
        notes: '',
        dueAt: DateTime(2026, 11, 22, 23, 59),
        doAt: DateTime(2026, 11, 25),
        priority: TaskPriority.high,
        isCompleted: false,
        createdAt: created,
        updatedAt: created,
        completedAt: null,
      );
      final dueAndPlannedSameDay = PlannerTask(
        id: 2,
        title: 'Same Day Quiz',
        notes: '',
        dueAt: DateTime(2026, 11, 26, 18, 0),
        doAt: DateTime(2026, 11, 26),
        priority: TaskPriority.medium,
        isCompleted: false,
        createdAt: created,
        updatedAt: created,
        completedAt: null,
      );

      final snapshot = PlannerSnapshot(
        now: now,
        tasks: [overdueWithFutureDo, dueAndPlannedSameDay],
        schedules: const [],
      );

      final dueDayMarkers = snapshot.markersFor(DateTime(2026, 11, 22));
      expect(dueDayMarkers.hasOverdueTask, isTrue);
      expect(dueDayMarkers.hasUpcomingIncompleteTask, isFalse);

      final futureDoMarkers = snapshot.markersFor(DateTime(2026, 11, 25));
      expect(futureDoMarkers.hasOverdueTask, isFalse);
      expect(futureDoMarkers.hasUpcomingIncompleteTask, isTrue);
      expect(futureDoMarkers.hasIncompleteTask, isTrue);

      expect(
        snapshot
            .dayAgenda(DateTime(2026, 11, 22))
            .taskRoleOnDay(overdueWithFutureDo),
        PlannerDayTaskRole.due,
      );
      expect(
        snapshot
            .dayAgenda(DateTime(2026, 11, 25))
            .taskRoleOnDay(overdueWithFutureDo),
        PlannerDayTaskRole.planned,
      );
      final sameDayAgenda = snapshot.dayAgenda(DateTime(2026, 11, 26));
      expect(sameDayAgenda.tasks, hasLength(1));
      expect(
        sameDayAgenda.taskRoleOnDay(dueAndPlannedSameDay),
        PlannerDayTaskRole.dueAndPlanned,
      );

      final novMonthTasks = snapshot.monthTaskAgendas(DateTime(2026, 11));
      expect(novMonthTasks.map((d) => d.date), [
        DateTime(2026, 11, 22),
        DateTime(2026, 11, 25),
        DateTime(2026, 11, 26),
      ]);
      expect(novMonthTasks.every((d) => d.classes.isEmpty), isTrue);
    });
  });

  group('PlannerScreen widget', () {
    late MemoryTaskRepository tasks;
    late MemoryOrganizationRepository organization;
    late MemoryScheduleRepository schedules;
    late FakeBrightspaceApi api;
    late BrightspaceRepository brightspace;
    late FakeReminderScheduler reminderScheduler;

    setUp(() {
      tasks = MemoryTaskRepository();
      organization = MemoryOrganizationRepository();
      schedules = MemoryScheduleRepository(organization);
      api = FakeBrightspaceApi();
      brightspace = BrightspaceRepository(
        api: api,
        storage: MemoryBrightspaceStorage(),
      );
      reminderScheduler = FakeReminderScheduler();
    });

    tearDown(() async {
      api.close();
      await schedules.close();
      await organization.close();
      await tasks.close();
    });

    Future<void> launchPlanner(
      WidgetTester tester, {
      required DateTime now,
      bool largeText = false,
    }) async {
      if (largeText) {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskRepositoryProvider.overrideWithValue(tasks),
            organizationRepositoryProvider.overrideWithValue(organization),
            scheduleRepositoryProvider.overrideWithValue(schedules),
            brightspaceRepositoryProvider.overrideWithValue(brightspace),
            brightspaceSyncSchedulerProvider.overrideWithValue(
              FakeBrightspaceSyncScheduler(),
            ),
            reminderSchedulerProvider.overrideWithValue(reminderScheduler),
            homeClockProvider.overrideWithValue(() => now),
          ],
          child: const TaskspaceApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Schedule'),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Calendar opens on This week, drills into Day, switches to Month tasks, collapses to strip, and adds prefilled tasks',
      (tester) async {
        final now = DateTime(2026, 11, 23, 9, 30); // Monday
        final mathId = await organization.create(
          OrganizationKind.subject,
          'Discrete Math',
        );
        final csId = await organization.create(
          OrganizationKind.subject,
          'Operating Systems',
        );
        await schedules.createSchedules([
          ClassScheduleDraft(
            subjectId: mathId,
            day: Weekday.monday,
            startMinutes: 9 * 60,
            endMinutes: 10 * 60 + 30,
            location: 'Room 101',
            reminderMinutesBefore: 15,
          ),
          ClassScheduleDraft(
            subjectId: csId,
            day: Weekday.wednesday,
            startMinutes: 14 * 60,
            endMinutes: 15 * 60 + 30,
            location: 'Lab 204',
          ),
        ]);
        await tasks.createTask(
          TaskDraft(
            title: 'Submit Problem Set 4',
            dueAt: DateTime(2026, 11, 23, 23, 59),
            priority: TaskPriority.high,
            subjectId: mathId,
          ),
        );
        await tasks.createTask(
          TaskDraft(
            title: 'Read Kernel Chapter',
            dueAt: DateTime(2026, 11, 25, 18, 0),
            priority: TaskPriority.medium,
            subjectId: csId,
          ),
        );
        await tasks.createTask(
          TaskDraft(
            title: 'Planned Essay Draft',
            dueAt: DateTime(2026, 11, 27, 23, 59),
            doAt: DateTime(2026, 11, 25),
            priority: TaskPriority.low,
          ),
        );
        await tasks.createTask(
          TaskDraft(
            title: 'December Essay',
            dueAt: DateTime(2026, 12, 2, 23, 59),
          ),
        );

        await launchPlanner(tester, now: now);

        // Opens on inline Month calendar with "This week" agenda scope by default.
        expect(find.text('November 2026'), findsOneWidget);
        expect(find.text('Calendar'), findsOneWidget);
        expect(find.text('Classes'), findsOneWidget);
        expect(find.text('This week'), findsOneWidget);

        // Step directly to next week in 1 tap while keeping the Month grid open.
        await tester.tap(find.byTooltip('Next week'));
        await tester.pumpAndSettle();
        expect(find.text('Nov 30 – Dec 6'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('December Essay'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('December Essay'), findsOneWidget);

        // Step back to This week.
        final listScrollable = find
            .descendant(
              of: find.byKey(const ValueKey('schedule-calendar-list')),
              matching: find.byType(Scrollable),
            )
            .first;
        final prevWeek = find.byTooltip('Previous week');
        await tester.scrollUntilVisible(
          prevWeek,
          -200,
          scrollable: listScrollable,
        );
        await tester.ensureVisible(prevWeek);
        await tester.pumpAndSettle();
        await tester.tap(prevWeek);
        await tester.pumpAndSettle();
        expect(find.text('This week'), findsOneWidget);

        // Full Mon-Sun week shows both Monday and Wednesday items.
        await tester.scrollUntilVisible(
          find.text('Submit Problem Set 4'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Discrete Math'), findsWidgets);
        expect(find.text('NOW'), findsOneWidget);
        expect(find.text('Submit Problem Set 4'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Read Kernel Chapter'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Operating Systems'), findsWidgets);
        expect(find.text('Read Kernel Chapter'), findsOneWidget);

        // Scroll back up to Month grid and tap Nov 25 to switch to Day scope.
        await tester.scrollUntilVisible(
          find.text('November 2026'),
          -200,
          scrollable: find.byType(Scrollable).last,
        );
        final nov25 = find.descendant(
          of: find.byType(GridView),
          matching: find.text('25'),
        );
        await tester.ensureVisible(nov25);
        await tester.pumpAndSettle();
        await tester.tap(nov25);
        await tester.pumpAndSettle();

        expect(find.text('Wed, Nov 25'), findsOneWidget);
        expect(find.text('Submit Problem Set 4'), findsNothing);
        await tester.scrollUntilVisible(
          find.text('Planned Essay Draft'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Read Kernel Chapter'), findsOneWidget);
        expect(find.text('Planned Essay Draft'), findsOneWidget);
        expect(find.text('Due'), findsWidgets);
        expect(find.text('Planned'), findsOneWidget);

        // Toggle task completion inline from Schedule.
        final checkboxFinder = find.bySemanticsLabel(
          'Complete Read Kernel Chapter',
        );
        await Scrollable.ensureVisible(
          tester.element(checkboxFinder),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(checkboxFinder);
        await tester.pumpAndSettle();
        expect(
          tasks.records.values
              .singleWhere((t) => t.title == 'Read Kernel Chapter')
              .isCompleted,
          isTrue,
        );

        // Dismiss Undo snackbar before tapping FAB.
        ScaffoldMessenger.of(tester.element(find.byType(Scaffold).last))
            .hideCurrentSnackBar();
        await tester.pumpAndSettle();

        // Add a task directly for selected date (Nov 25) via Quick Add sheet.
        await tester.tap(find.widgetWithText(FloatingActionButton, 'Add task'));
        await tester.pumpAndSettle();
        expect(find.text('Nov 25'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('quick-task-title')),
          'Prep Wed Lab',
        );
        await tester.tap(find.byKey(const ValueKey('quick-task-submit')));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Prep Wed Lab'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Prep Wed Lab'), findsOneWidget);

        // Open the tappable agenda scope sheet and switch to Month tasks.
        final scopeButton = find.byKey(
          const ValueKey('schedule-agenda-scope-button'),
        );
        await tester.scrollUntilVisible(
          scopeButton,
          -200,
          scrollable: listScrollable,
        );
        await tester.ensureVisible(scopeButton);
        await tester.pumpAndSettle();
        await tester.tap(scopeButton);
        await tester.pumpAndSettle();
        expect(find.text('Agenda view'), findsOneWidget);
        await tester.tap(find.text('Month tasks'));
        await tester.pumpAndSettle();
        expect(find.text('November 2026 tasks'), findsOneWidget);
        // Month tasks always shows the month grid (no week-strip toggle), and
        // hides the Today button while viewing the current month even though
        // the date anchor was Nov 25.
        expect(
          find.byKey(const ValueKey('schedule-calendar-collapse')),
          findsNothing,
        );
        expect(find.widgetWithText(TextButton, 'Today'), findsNothing);
        // Repeating classes are omitted in Month tasks view.
        expect(find.text('Room 101'), findsNothing);
        expect(find.text('NOW'), findsNothing);

        // Page to December -> Month tasks updates automatically to December Essay
        // and Today button appears because visible month != current month.
        final nextMonth = find.byTooltip('Next month');
        await tester.scrollUntilVisible(
          nextMonth,
          -200,
          scrollable: listScrollable,
        );
        await tester.ensureVisible(nextMonth);
        await tester.pumpAndSettle();
        await tester.tap(nextMonth);
        await tester.pumpAndSettle();
        expect(find.text('December 2026'), findsOneWidget);
        expect(find.text('December 2026 tasks'), findsOneWidget);
        expect(find.widgetWithText(TextButton, 'Today'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('December Essay'),
          200,
          scrollable: listScrollable,
        );
        expect(find.text('December Essay'), findsOneWidget);

        // Switch back to Week, collapse to week strip, then verify Month tasks
        // temporarily opens the month grid and restores the strip on exit.
        await tester.scrollUntilVisible(
          scopeButton,
          -200,
          scrollable: listScrollable,
        );
        await tester.ensureVisible(scopeButton);
        await tester.pumpAndSettle();
        await tester.tap(scopeButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Week'));
        await tester.pumpAndSettle();

        final collapseBtn = find.text('Show week strip');
        await tester.scrollUntilVisible(
          collapseBtn,
          -200,
          scrollable: listScrollable,
        );
        await tester.ensureVisible(collapseBtn);
        await tester.pumpAndSettle();
        await tester.tap(collapseBtn);
        await tester.pumpAndSettle();
        expect(find.text('Nov 30 – Dec 6, 2026'), findsOneWidget);
        expect(find.text('Show month grid'), findsOneWidget);

        // Entering Month tasks while collapsed temporarily shows the month grid.
        await tester.ensureVisible(scopeButton);
        await tester.pumpAndSettle();
        await tester.tap(scopeButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Month tasks'));
        await tester.pumpAndSettle();
        expect(find.text('December 2026'), findsOneWidget);
        expect(find.text('Show month grid'), findsNothing);

        // Leaving Month tasks restores the collapsed week strip preference.
        await tester.ensureVisible(scopeButton);
        await tester.pumpAndSettle();
        await tester.tap(scopeButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Week'));
        await tester.pumpAndSettle();
        expect(find.text('Nov 30 – Dec 6, 2026'), findsOneWidget);
        expect(find.text('Show month grid'), findsOneWidget);

        // Jump back to Today.
        final todayButton = find.widgetWithText(TextButton, 'Today');
        await tester.ensureVisible(todayButton);
        await tester.pumpAndSettle();
        await tester.tap(todayButton);
        await tester.pumpAndSettle();
        expect(find.text('Nov 23 – Nov 29, 2026'), findsOneWidget);
        expect(find.widgetWithText(TextButton, 'Today'), findsNothing);
      },
    );

    testWidgets('Planner views fit a narrow screen with large text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // November 2026 is a 6-row month grid (Oct 26 -> Dec 6).
      final now = DateTime(2026, 11, 23, 9, 30);
      final subjectId = await organization.create(
        OrganizationKind.subject,
        'Software Engineering Architecture',
      );
      await schedules.createSchedules([
        ClassScheduleDraft(
          subjectId: subjectId,
          day: Weekday.monday,
          startMinutes: 9 * 60,
          endMinutes: 10 * 60 + 30,
          location: 'Engineering Building Room 204',
        ),
      ]);
      await tasks.createTask(
        TaskDraft(
          title: 'Finish Milestone Planning Document',
          dueAt: DateTime(2026, 11, 23, 23, 59),
          priority: TaskPriority.high,
          subjectId: subjectId,
        ),
      );

      final semanticsHandle = tester.ensureSemantics();
      try {
        await launchPlanner(tester, now: now, largeText: true);
        expect(find.text('November 2026'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Verify day cells expose screen-reader tap action semantics.
        final todaySemantics = tester.getSemantics(
          find.bySemanticsLabel(RegExp('Nov 23.*today')),
        );
        expect(
          todaySemantics.getSemanticsData().hasAction(SemanticsAction.tap),
          isTrue,
        );
      } finally {
        semanticsHandle.dispose();
      }

      // Exercise scope bottom sheet at 2.0x text scale on 320px width.
      final calendarScrollable = find
          .descendant(
            of: find.byKey(const ValueKey('schedule-calendar-list')),
            matching: find.byType(Scrollable),
          )
          .first;
      final scopeButton = find.byKey(
        const ValueKey('schedule-agenda-scope-button'),
      );
      await tester.scrollUntilVisible(
        scopeButton,
        150,
        scrollable: calendarScrollable,
      );
      await tester.ensureVisible(scopeButton);
      await tester.pumpAndSettle();
      await tester.tap(scopeButton);
      await tester.pumpAndSettle();
      expect(find.text('Agenda view'), findsOneWidget);
      final monthTasksOption = find.text('Month tasks');
      await tester.ensureVisible(monthTasksOption);
      await tester.pumpAndSettle();
      await tester.tap(monthTasksOption);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Exercise calendar collapse toggle on narrow screen (available in Week/Day).
      await tester.scrollUntilVisible(
        scopeButton,
        150,
        scrollable: calendarScrollable,
      );
      await tester.ensureVisible(scopeButton);
      await tester.pumpAndSettle();
      await tester.tap(scopeButton);
      await tester.pumpAndSettle();
      final selectedDayOption = find.text('Selected day');
      await tester.ensureVisible(selectedDayOption);
      await tester.pumpAndSettle();
      await tester.tap(selectedDayOption);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final collapseBtn = find.text('Show week strip');
      await tester.scrollUntilVisible(
        collapseBtn,
        -200,
        scrollable: calendarScrollable,
      );
      await tester.ensureVisible(collapseBtn);
      await tester.pumpAndSettle();
      await tester.tap(collapseBtn);
      await tester.pumpAndSettle();
      expect(find.text('Show month grid'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Nov 23 – Nov 29, 2026'),
        -200,
        scrollable: calendarScrollable,
      );
      expect(find.text('Nov 23 – Nov 29, 2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
