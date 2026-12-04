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

import '../../../support/brightspace_fakes.dart';
import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_schedule_repository.dart';
import '../../../support/memory_task_repository.dart';

void main() {
  group('buildHomeOverview', () {
    test(
      'filters today classes, overdue tasks, and upcoming 7-day deadlines',
      () {
        final now = DateTime(2026, 11, 23, 10, 0); // Monday
        final created = DateTime(2026, 11, 1);
        final tasks = [
          PlannerTask(
            id: 1,
            title: 'Overdue High',
            notes: '',
            dueAt: DateTime(2026, 11, 22, 23, 59),
            priority: TaskPriority.high,
            isCompleted: false,
            createdAt: created,
            updatedAt: created,
            completedAt: null,
          ),
          PlannerTask(
            id: 2,
            title: 'Overdue Older',
            notes: '',
            dueAt: DateTime(2026, 11, 20, 9, 0),
            priority: TaskPriority.low,
            isCompleted: false,
            createdAt: created,
            updatedAt: created,
            completedAt: null,
          ),
          PlannerTask(
            id: 3,
            title: 'Completed Overdue',
            notes: '',
            dueAt: DateTime(2026, 11, 19, 9, 0),
            priority: TaskPriority.high,
            isCompleted: true,
            createdAt: created,
            updatedAt: created,
            completedAt: created,
          ),
          PlannerTask(
            id: 4,
            title: 'Due Right Now',
            notes: '',
            dueAt: now,
            priority: TaskPriority.medium,
            isCompleted: false,
            createdAt: created,
            updatedAt: created,
            completedAt: null,
          ),
          PlannerTask(
            id: 5,
            title: 'Due Day 7 End',
            notes: '',
            dueAt: DateTime(2026, 11, 30, 23, 59),
            priority: TaskPriority.medium,
            isCompleted: false,
            createdAt: created,
            updatedAt: created,
            completedAt: null,
          ),
          PlannerTask(
            id: 6,
            title: 'Due Day 8 Excluded',
            notes: '',
            dueAt: DateTime(2026, 12, 1, 0, 0),
            priority: TaskPriority.high,
            isCompleted: false,
            createdAt: created,
            updatedAt: created,
            completedAt: null,
          ),
          PlannerTask(
            id: 7,
            title: 'No Deadline',
            notes: '',
            dueAt: null,
            priority: TaskPriority.low,
            isCompleted: false,
            createdAt: created,
            updatedAt: created,
            completedAt: null,
          ),
        ];

        final schedules = [
          ClassScheduleEntry(
            id: 1,
            subjectId: 1,
            subjectName: 'Algorithms',
            day: Weekday.monday,
            startMinutes: 13 * 60,
            endMinutes: 14 * 60 + 30,
            location: 'Lab 1',
            createdAt: created,
            updatedAt: created,
          ),
          ClassScheduleEntry(
            id: 2,
            subjectId: 2,
            subjectName: 'Software Engineering',
            day: Weekday.monday,
            startMinutes: 9 * 60,
            endMinutes: 10 * 60 + 30,
            location: 'Room 302',
            createdAt: created,
            updatedAt: created,
          ),
          ClassScheduleEntry(
            id: 3,
            subjectId: 3,
            subjectName: 'Operating Systems',
            day: Weekday.tuesday,
            startMinutes: 8 * 60,
            endMinutes: 9 * 60,
            location: 'Online',
            createdAt: created,
            updatedAt: created,
          ),
        ];

        final overview = buildHomeOverview(
          tasks: tasks,
          schedules: schedules,
          now: now,
        );

        expect(overview.todayClasses.map((c) => c.subjectName), [
          'Software Engineering',
          'Algorithms',
        ]);
        expect(overview.overdueTasks.map((t) => t.title), [
          'Overdue Older',
          'Overdue High',
        ]);
        expect(overview.upcomingTasks.map((t) => t.title), [
          'Due Right Now',
          'Due Day 7 End',
        ]);
        expect(overview.todayDueTasks.map((t) => t.title), ['Due Right Now']);
        expect(overview.futureUpcomingTasks.map((t) => t.title), [
          'Due Day 7 End',
        ]);
      },
    );

    test('shared date predicates handle exact deadline equality, midnight, and DST boundaries', () {
      final created = DateTime(2026, 3, 1);
      final springForwardDay = DateTime(2026, 3, 8, 23, 59);
      final exactNowTask = PlannerTask(
        id: 1,
        title: 'Exact Now',
        notes: '',
        dueAt: springForwardDay,
        priority: TaskPriority.medium,
        isCompleted: false,
        createdAt: created,
        updatedAt: created,
        completedAt: null,
      );
      final midnightTomorrowTask = PlannerTask(
        id: 2,
        title: 'Midnight Tomorrow',
        notes: '',
        dueAt: DateTime(2026, 3, 9, 0, 0),
        priority: TaskPriority.medium,
        isCompleted: false,
        createdAt: created,
        updatedAt: created,
        completedAt: null,
      );
      final daySevenEndTask = PlannerTask(
        id: 3,
        title: 'Day 7 End',
        notes: '',
        dueAt: DateTime(2026, 3, 15, 23, 59, 59),
        priority: TaskPriority.medium,
        isCompleted: false,
        createdAt: created,
        updatedAt: created,
        completedAt: null,
      );
      final dayEightMidnightTask = PlannerTask(
        id: 4,
        title: 'Day 8 Midnight',
        notes: '',
        dueAt: DateTime(2026, 3, 16, 0, 0),
        priority: TaskPriority.medium,
        isCompleted: false,
        createdAt: created,
        updatedAt: created,
        completedAt: null,
      );

      expect(isTaskOverdue(exactNowTask, springForwardDay), isFalse);
      expect(isTaskDueTodayRemaining(exactNowTask, springForwardDay), isTrue);
      expect(isTaskFutureUpcoming(exactNowTask, springForwardDay), isFalse);

      expect(
        isTaskDueTodayRemaining(midnightTomorrowTask, springForwardDay),
        isFalse,
      );
      expect(
        isTaskFutureUpcoming(midnightTomorrowTask, springForwardDay),
        isTrue,
      );
      expect(isTaskFutureUpcoming(daySevenEndTask, springForwardDay), isTrue);
      expect(
        isTaskFutureUpcoming(dayEightMidnightTask, springForwardDay),
        isFalse,
      );
    });
  });

  group('HomeScreen widget', () {
    late MemoryTaskRepository tasks;
    late MemoryOrganizationRepository organization;
    late MemoryScheduleRepository schedules;
    late FakeBrightspaceApi api;
    late BrightspaceRepository brightspace;

    setUp(() {
      tasks = MemoryTaskRepository();
      organization = MemoryOrganizationRepository();
      schedules = MemoryScheduleRepository(organization);
      api = FakeBrightspaceApi();
      brightspace = BrightspaceRepository(
        api: api,
        storage: MemoryBrightspaceStorage(),
      );
    });

    tearDown(() async {
      api.close();
      await schedules.close();
      await organization.close();
      await tasks.close();
    });

    Future<void> launch(
      WidgetTester tester, {
      DateTime? fixedNow,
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
            if (fixedNow != null)
              homeClockProvider.overrideWithValue(() => fixedNow),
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
    }

    testWidgets(
      'displays empty messages, populated sections, quick completion, and navigation',
      (tester) async {
        final fixedNow = DateTime(2026, 11, 23, 9, 30); // Monday 9:30 AM
        await launch(tester, fixedNow: fixedNow);

        expect(find.widgetWithText(AppBar, 'Today'), findsOneWidget);
        expect(find.text('Nothing scheduled for today.'), findsOneWidget);
        expect(find.text('View calendar'), findsOneWidget);
        expect(find.text('Upcoming'), findsNothing);

        final subjectId = await organization.create(
          OrganizationKind.subject,
          'Software Engineering 2',
        );
        final folderId = await organization.create(
          OrganizationKind.folder,
          'Labs',
        );
        await schedules.createSchedules([
          ClassScheduleDraft(
            subjectId: subjectId,
            day: Weekday.monday,
            startMinutes: 9 * 60,
            endMinutes: 10 * 60 + 30,
            location: 'Room 302',
          ),
          ClassScheduleDraft(
            subjectId: subjectId,
            day: Weekday.tuesday,
            startMinutes: 13 * 60,
            endMinutes: 14 * 60,
          ),
        ]);

        await tasks.createTask(
          TaskDraft(
            title: 'Submit Proposal',
            dueAt: DateTime(2026, 11, 22, 23, 59),
            priority: TaskPriority.high,
            subjectId: subjectId,
          ),
        );
        await tasks.createTask(
          TaskDraft(
            title: 'Quiz Tonight',
            dueAt: DateTime(2026, 11, 23, 20, 0),
            subjectId: subjectId,
          ),
        );
        await tasks.createTask(
          TaskDraft(
            title: 'Lab Exercise 4',
            dueAt: DateTime(2026, 11, 25, 17, 0),
            subjectId: subjectId,
            folderId: folderId,
          ),
        );
        await tasks.createTask(
          TaskDraft(title: 'Final Exam', dueAt: DateTime(2026, 12, 15, 9, 0)),
        );
        await tester.pumpAndSettle();

        expect(find.text('1 due today'), findsOneWidget);
        expect(find.text('1 overdue'), findsOneWidget);
        expect(find.text('1 upcoming'), findsOneWidget);
        expect(find.text('Submit Proposal'), findsOneWidget);
        expect(find.text('Quiz Tonight'), findsOneWidget);
        expect(find.text('Lab Exercise 4'), findsNothing);
        expect(find.text('Final Exam'), findsNothing);
        expect(find.text('NOW'), findsOneWidget);
        expect(find.text('Room 302'), findsOneWidget);

        // Leave a stale search query and collapsed group in Tasks, then verify
        // Home glance pills reset stale filters and match 1-to-1 counts.
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Tasks'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('task-search-field')),
          'Final Exam',
        );
        await tester.pumpAndSettle();
        expect(find.text('Final Exam'), findsWidgets);
        expect(find.text('Quiz Tonight'), findsNothing);

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Home'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('1 due today'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(AppBar, 'Tasks'), findsOneWidget);
        expect(find.text('Quiz Tonight'), findsOneWidget);
        expect(find.text('Lab Exercise 4'), findsNothing);
        expect(find.widgetWithText(InputChip, 'Today'), findsOneWidget);

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Home'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('1 upcoming'));
        await tester.pumpAndSettle();
        expect(find.text('Lab Exercise 4'), findsOneWidget);
        expect(find.text('Quiz Tonight'), findsNothing);
        expect(find.widgetWithText(InputChip, 'Upcoming'), findsOneWidget);

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Home'),
          ),
        );
        await tester.pumpAndSettle();

        // Completing an overdue task removes it from Overdue tasks.
        await tester.tap(find.byType(Checkbox).first);
        await tester.pumpAndSettle();
        expect(find.text('1 overdue'), findsNothing);
        expect(find.text('Submit Proposal'), findsNothing);

        // Tap Today's class in timeline to open Edit class screen.
        await tester.tap(find.text('Software Engineering 2').first);
        await tester.pumpAndSettle();
        expect(find.text('Edit class'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        // Browse away in Schedule, then return via Home Calendar shortcut to verify reset to today.
        await tester.tap(find.widgetWithText(TextButton, 'Calendar'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(AppBar, 'Schedule'), findsOneWidget);
        await tester.tap(find.byTooltip('Next month'));
        await tester.pumpAndSettle();
        expect(find.text('December 2026'), findsOneWidget);

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Home'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(TextButton, 'Calendar'));
        await tester.pumpAndSettle();
        expect(find.text('November 2026'), findsOneWidget);
      },
    );

    testWidgets('Home overview fits a narrow screen with large text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fixedNow = DateTime(2026, 11, 23, 9, 30);
      final subjectId = await organization.create(
        OrganizationKind.subject,
        'Software Engineering 2 Lecture',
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
          title: 'Submit Sprint 1 Prototype Documentation',
          dueAt: DateTime(2026, 11, 22, 23, 59),
          subjectId: subjectId,
        ),
      );

      await launch(tester, fixedNow: fixedNow, largeText: true);
      expect(find.text('Today'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
