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
      expect(mondayMarkers.hasOverdueTask, isTrue);
      expect(mondayMarkers.hasCompletedTask, isTrue);

      final week = snapshot.weekAgenda(DateTime(2026, 11, 25));
      expect(week, hasLength(7));
      expect(week.first.date, DateTime(2026, 11, 23));
      expect(week[2].tasks.map((t) => t.title), ['Wednesday assignment']);
      expect(week.last.date, DateTime(2026, 11, 29));
      expect(week.last.isEmpty, isTrue);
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
          child: largeText
              ? const MediaQuery(
                  data: MediaQueryData(textScaler: TextScaler.linear(2)),
                  child: TaskspaceApp(),
                )
              : const TaskspaceApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Planner'),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Day and Week planner views display tasks and classes by date and add prefilled tasks',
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
            title: 'December Essay',
            dueAt: DateTime(2026, 12, 2, 23, 59),
          ),
        );

        await launchPlanner(tester, now: now);

        // Today (Monday Nov 23) is selected initially.
        expect(find.text('November 2026'), findsOneWidget);
        expect(find.text('Discrete Math'), findsWidgets);
        expect(find.text('9:00 AM – 10:30 AM · In progress'), findsOneWidget);
        expect(find.text('Submit Problem Set 4'), findsOneWidget);
        expect(find.text('Read Kernel Chapter'), findsNothing);

        // Select Wednesday Nov 25 on the calendar.
        await tester.tap(find.byKey(const ValueKey('planner-day-2026-11-25')));
        await tester.pumpAndSettle();
        expect(find.text('Operating Systems'), findsWidgets);
        expect(find.text('Read Kernel Chapter'), findsOneWidget);
        expect(find.text('Submit Problem Set 4'), findsNothing);
        expect(find.text('Today'), findsOneWidget);

        // Toggle task completion inline from Planner.
        final checkboxFinder = find.byType(Checkbox).first;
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

        // Add a task directly for selected date (Nov 25).
        await tester.tap(find.text('Add task'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Wed, Nov 25'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('task-title')),
          'Prep Wed Lab',
        );
        await tester.pumpAndSettle();
        final createFinder = find.text('Create task');
        await tester.scrollUntilVisible(
          createFinder,
          200,
          scrollable: find
              .descendant(
                of: find.byType(SingleChildScrollView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.ensureVisible(createFinder);
        await tester.pumpAndSettle();
        await tester.tap(createFinder);
        await tester.pumpAndSettle();
        expect(find.text('Task details'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Planner'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Prep Wed Lab'), findsOneWidget);

        // Navigate to next month and back via Today.
        final nextMonthFinder = find.byTooltip('Next month');
        await Scrollable.ensureVisible(
          tester.element(nextMonthFinder),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(nextMonthFinder);
        await tester.pumpAndSettle();
        expect(find.text('December 2026'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('planner-day-2026-12-02')));
        await tester.pumpAndSettle();
        expect(find.text('December Essay'), findsOneWidget);

        await Scrollable.ensureVisible(
          tester.element(find.text('Today')),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Today'));
        await tester.pumpAndSettle();
        expect(find.text('Submit Problem Set 4'), findsOneWidget);

        // Switch to Week view.
        await Scrollable.ensureVisible(
          tester.element(find.text('Week')),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Week'));
        await tester.pumpAndSettle();
        expect(find.text('Nov 23 – Nov 29, 2026'), findsOneWidget);
        expect(find.text('Monday, November 23, 2026'), findsOneWidget);
        expect(find.text('Sunday, November 29, 2026'), findsOneWidget);
        expect(find.text('Submit Problem Set 4'), findsOneWidget);
        expect(find.text('Read Kernel Chapter'), findsOneWidget);

        await tester.tap(find.byTooltip('Next week'));
        await tester.pumpAndSettle();
        expect(find.text('Nov 30 – Dec 6, 2026'), findsOneWidget);
        expect(find.text('December Essay'), findsOneWidget);
      },
    );

    testWidgets('Planner views fit a narrow screen with large text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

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

      await launchPlanner(tester, now: now, largeText: true);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
