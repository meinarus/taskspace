import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskspace/app/app.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/app/router.dart';
import 'package:taskspace/data/repositories/brightspace_repository.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/ui/features/brightspace/view_models/brightspace_providers.dart';
import 'package:taskspace/ui/features/schedule/view_models/schedule_providers.dart';

import '../../../support/brightspace_fakes.dart';
import '../../../support/fake_reminder_scheduler.dart';
import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_schedule_repository.dart';
import '../../../support/memory_task_repository.dart';

void main() {
  late MemoryBrightspaceStorage storage;
  late FakeBrightspaceApi api;
  late BrightspaceRepository repository;
  late FakeBrightspaceBrowserSession browser;
  late FakeBrightspaceSyncScheduler scheduler;
  late MemoryTaskRepository tasks;
  late MemoryOrganizationRepository organization;
  late MemoryScheduleRepository schedules;
  late FakeReminderScheduler reminders;

  setUp(() {
    storage = MemoryBrightspaceStorage();
    api = FakeBrightspaceApi();
    repository = BrightspaceRepository(api: api, storage: storage);
    browser = FakeBrightspaceBrowserSession();
    scheduler = FakeBrightspaceSyncScheduler();
    tasks = MemoryTaskRepository();
    organization = MemoryOrganizationRepository();
    schedules = MemoryScheduleRepository(organization);
    reminders = FakeReminderScheduler();
  });
  tearDown(() async {
    api.close();
    await schedules.close();
    await tasks.close();
    await organization.close();
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.pumpAndSettle();
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find
            .byWidgetPredicate(
              (widget) => widget is Scrollable && widget.axis == Axis.vertical,
            )
            .last,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> launch(WidgetTester tester, {bool largeText = false}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          organizationRepositoryProvider.overrideWithValue(organization),
          scheduleRepositoryProvider.overrideWithValue(schedules),
          schedulesProvider.overrideWith((ref) => Stream.value(const [])),
          brightspaceRepositoryProvider.overrideWithValue(repository),
          brightspaceBrowserSessionProvider.overrideWithValue(browser),
          brightspaceSyncSchedulerProvider.overrideWithValue(scheduler),
          reminderSchedulerProvider.overrideWithValue(reminders),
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
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TaskspaceApp)),
    );
    container.read(routerProvider).push('/brightspace');
    await tester.pumpAndSettle();
  }

  Future<void> connect() async {
    await repository.connect('https://school.example', testCredentials);
  }

  testWidgets(
    'Bulk selection follows the current semester, pinned tab, and search without clearing other courses',
    (tester) async {
      const firstTerm = BrightspaceSemester(id: '7', name: 'Current semester');
      const secondTerm = BrightspaceSemester(
        id: '8',
        name: 'Previous semester',
      );
      api.courses = [
        BrightspaceCourse(
          id: '101',
          name: 'Software Engineering',
          pinnedAt: DateTime.utc(2026),
          semesters: const [firstTerm],
        ),
        const BrightspaceCourse(
          id: '102',
          name: 'Algorithms',
          semesters: [firstTerm],
        ),
        const BrightspaceCourse(
          id: '103',
          name: 'Orientation',
          semesters: [secondTerm],
        ),
        BrightspaceCourse(
          id: '104',
          name: 'Project',
          pinnedAt: DateTime.utc(2026),
          semesters: const [secondTerm],
        ),
      ];
      await connect();
      await repository.saveSelection({'103'});
      await launch(tester);
      await tap(tester, find.text('Manage courses'));
      await tap(tester, find.byKey(const ValueKey('course-tab-semester-7')));
      await tap(tester, find.text('Select all'));
      expect(find.text('3 selected'), findsOneWidget);
      await tap(tester, find.text('Select all'));
      expect(find.text('1 selected'), findsOneWidget);
      await tap(tester, find.text('Select all'));
      await tap(tester, find.byKey(const ValueKey('course-tab-pinned')));
      await tap(tester, find.text('Select all'));
      expect(find.text('4 selected'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('course-search')), 'Project');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Select all'));
      expect(find.text('3 selected'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('course-search')),
        'no matching course',
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const Key('select-all-courses')),
            )
            .onChanged,
        isNull,
      );
      // Editing the selection does not save until Save courses is pressed.
      expect((await repository.readAccount())!.selectedCourseIds, {'103'});
      await tap(tester, find.text('Save courses'));
      expect((await repository.readAccount())!.selectedCourseIds, {
        '101',
        '102',
        '103',
      });
    },
  );

  testWidgets('All tab can select every course and clear the saved selection', (
    tester,
  ) async {
    await connect();
    await repository.saveSelection({'101'});
    await launch(tester);
    await tap(tester, find.text('Manage courses'));
    expect(
      tester
          .widget<CheckboxListTile>(find.byKey(const Key('select-all-courses')))
          .value,
      isNull,
    );

    await tap(tester, find.text('Select all'));
    expect(find.text('2 selected'), findsOneWidget);
    expect(
      tester
          .widget<CheckboxListTile>(find.byKey(const Key('select-all-courses')))
          .value,
      isTrue,
    );

    await tap(tester, find.text('Save courses'));
    expect((await repository.readAccount())!.selectedCourseIds, {'101', '102'});
    await tap(tester, find.text('Manage courses'));
    await tap(tester, find.text('Select all'));
    expect(find.text('0 selected'), findsOneWidget);
    expect(
      tester
          .widget<CheckboxListTile>(find.byKey(const Key('select-all-courses')))
          .value,
      isFalse,
    );

    await tap(tester, find.text('Save courses'));
    expect((await repository.readAccount())!.selectedCourseIds, isEmpty);
  });

  testWidgets(
    'All, Pinned, and semester tabs share selections and search within the current tab',
    (tester) async {
      const firstTerm = BrightspaceSemester(
        id: '7',
        name: 'SY: 2627-1st Semester',
      );
      const secondTerm = BrightspaceSemester(
        id: '8',
        name: 'SY: 2526-2nd Semester',
      );
      api.courses = [
        BrightspaceCourse(
          id: '101',
          name: 'Software Engineering 2',
          code: 'SE2',
          pinnedAt: DateTime.utc(2026, 11, 20),
          semesters: const [firstTerm],
        ),
        const BrightspaceCourse(
          id: '102',
          name: 'Algorithms',
          code: 'CS2',
          semesters: [secondTerm],
        ),
        const BrightspaceCourse(id: '103', name: 'Orientation'),
        const BrightspaceCourse(
          id: '104',
          name: 'Project',
          semesters: [firstTerm, secondTerm],
        ),
      ];
      await connect();
      await launch(tester);
      await tap(tester, find.text('Manage courses'));
      expect(find.byKey(const ValueKey('course-tab-all')), findsOneWidget);
      expect(find.byKey(const ValueKey('course-tab-pinned')), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('course-tab-pinned')));
      expect(find.text('Algorithms'), findsNothing);
      expect(find.text('Orientation'), findsNothing);
      await tap(tester, find.byKey(const ValueKey('course-101')));
      await tap(tester, find.byKey(const ValueKey('course-tab-semester-8')));
      expect(find.text('Software Engineering 2'), findsNothing);
      await tap(tester, find.byKey(const ValueKey('course-102')));
      await tester.enterText(find.byKey(const Key('course-search')), 'SE2');
      await tester.pumpAndSettle();
      expect(find.text('No courses match your search.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('course-search')), '');
      await tap(tester, find.byKey(const ValueKey('course-tab-semester-7')));
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(const ValueKey('course-101')))
            .value,
        isTrue,
      );
      expect(find.text('Project'), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('course-tab-all')));
      await tap(tester, find.byKey(const ValueKey('course-103')));
      await tap(tester, find.text('Save courses'));
      expect((await repository.readAccount())!.selectedCourseIds, {
        '101',
        '102',
        '103',
      });
    },
  );

  testWidgets(
    'Hides Pinned without pinned courses and shows All when semester data is unavailable',
    (tester) async {
      api.semesterDetailsUnavailable = true;
      await connect();
      await launch(tester);
      await tap(tester, find.text('Manage courses'));
      expect(find.byKey(const ValueKey('course-tab-all')), findsOneWidget);
      expect(find.byKey(const ValueKey('course-tab-pinned')), findsNothing);
      expect(
        find.text(
          'Some semester details could not be loaded. All accessible courses are still listed in All.',
        ),
        findsOneWidget,
      );
      await tap(tester, find.byKey(const ValueKey('course-102')));
      await tap(tester, find.text('Save courses'));
      expect((await repository.readAccount())!.selectedCourseIds, {'102'});
    },
  );

  testWidgets('Validates the school address before opening sign-in', (
    tester,
  ) async {
    await launch(tester);
    await tap(tester, find.text('Connect Brightspace'));
    expect(
      find.text('Enter your school’s HTTPS Brightspace address.'),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const Key('brightspace-address')),
      'http://school.example',
    );
    await tap(tester, find.text('Connect Brightspace'));
    expect(
      find.text('Enter your school’s HTTPS Brightspace address.'),
      findsOneWidget,
    );
    expect(storage.value, isNull);
  });

  testWidgets(
    'Selects, searches, saves, and reselects courses, including clearing all',
    (tester) async {
      await connect();
      await launch(tester);
      await tap(tester, find.text('Manage courses'));
      await tap(tester, find.byKey(const ValueKey('course-101')));
      await tester.enterText(find.byKey(const Key('course-search')), 'CS2');
      await tester.pumpAndSettle();
      expect(find.text('Software Engineering 2'), findsNothing);
      await tap(tester, find.byKey(const ValueKey('course-102')));
      await tap(tester, find.text('Save courses'));
      expect(find.text('2 courses selected'), findsOneWidget);
      expect((await repository.readAccount())!.selectedCourseIds, {
        '101',
        '102',
      });
      await tap(tester, find.text('Manage courses'));
      await tap(tester, find.byKey(const ValueKey('course-101')));
      await tap(tester, find.byKey(const ValueKey('course-102')));
      await tap(tester, find.text('Save courses'));
      expect(find.text('0 courses selected'), findsOneWidget);
      expect((await repository.readAccount())!.selectedCourseIds, isEmpty);
    },
  );

  testWidgets('Back navigation confirms unsaved changes and can discard them', (
    tester,
  ) async {
    await connect();
    await launch(tester);
    await tap(tester, find.text('Manage courses'));
    await tap(tester, find.byKey(const ValueKey('course-101')));
    await tap(tester, find.byTooltip('Back'));
    expect(find.text('Discard course changes?'), findsOneWidget);
    await tap(tester, find.text('Keep editing'));
    expect(find.text('1 selected'), findsOneWidget);
    await tap(tester, find.byTooltip('Back'));
    await tap(tester, find.text('Discard'));
    expect(find.text('0 courses selected'), findsOneWidget);
    expect((await repository.readAccount())!.selectedCourseIds, isEmpty);
  });

  testWidgets(
    'Session expiry offers reconnect while preserving course selection',
    (tester) async {
      await connect();
      await repository.saveSelection({'101'});
      await launch(tester);
      api.failure = const BrightspaceException(BrightspaceFailure.expired);
      await tap(tester, find.text('Refresh courses'));
      expect(find.text('Reconnect Brightspace'), findsOneWidget);
      expect(find.text('1 course selected'), findsOneWidget);
      await tap(tester, find.text('Manage courses'));
      expect(
        find.text(
          'Showing saved courses. Reconnect Brightspace to update this list.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(const ValueKey('course-101')))
            .value,
        isTrue,
      );
    },
  );

  testWidgets('A failed save keeps the draft selection for retry', (
    tester,
  ) async {
    await connect();
    await launch(tester);
    await tap(tester, find.text('Manage courses'));
    await tap(tester, find.byKey(const ValueKey('course-101')));
    storage.failWrites = true;
    await tap(tester, find.text('Save courses'));
    expect(
      find.text('Could not access the saved connection. Try again.'),
      findsOneWidget,
    );
    expect(find.text('1 selected'), findsOneWidget);
    expect((await repository.readAccount())!.selectedCourseIds, isEmpty);
    storage.failWrites = false;
    await tap(tester, find.text('Save courses'));
    expect(find.text('1 course selected'), findsOneWidget);
  });

  testWidgets(
    'Disconnect requires confirmation and clears both saved and browser sessions',
    (tester) async {
      await connect();
      await repository.saveSelection({'101'});
      await launch(tester);
      await tap(tester, find.text('Disconnect Brightspace'));
      await tap(tester, find.text('Cancel'));
      expect(await repository.readAccount(), isNotNull);
      await tap(tester, find.text('Disconnect Brightspace'));
      await tap(tester, find.text('Disconnect'));
      expect(await repository.readAccount(), isNull);
      expect(browser.clearCount, 1);
      expect(find.text('Connect Brightspace'), findsOneWidget);
    },
  );

  testWidgets(
    'Long course names and large text remain usable on a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      api.courses = [
        const BrightspaceCourse(
          id: '101',
          name: 'Software Engineering 2 with a long course name and section information',
          semesters: [
            BrightspaceSemester(
              id: '7',
              name: 'School Year 2627-1st Semester with a long school label',
            ),
            BrightspaceSemester(
              id: '8',
              name: 'School Year 2526-2nd Semester with a long school label',
            ),
          ],
        ),
      ];
      await connect();
      await launch(tester, largeText: true);
      await tap(tester, find.text('Manage courses'));
      await tap(tester, find.byKey(const ValueKey('course-tab-semester-8')));
      expect(
        DefaultTabController.of(tester.element(find.byType(TabBar))).index,
        2,
      );
      await tap(tester, find.byKey(const ValueKey('course-101')));
      await tap(tester, find.text('Save courses'));
      expect((await repository.readAccount())!.selectedCourseIds, {'101'});
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Sync coursework requires selected courses, imports tasks, updates without duplicates, and shows source details',
    (tester) async {
      await connect();
      await launch(tester);

      expect(
        find.text(
          'Select at least one course to import assignments and quizzes.',
        ),
        findsOneWidget,
      );

      await tap(tester, find.text('Manage courses'));
      await tap(tester, find.byKey(const ValueKey('course-101')));
      await tap(tester, find.text('Save courses'));
      api.courseworkItems = [
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Software Engineering 2',
          itemId: '11',
          kind: BrightspaceItemKind.assignment,
          title: 'Sprint 1 Prototype',
          notes: 'Submit APK link.',
          dueAt: DateTime(2026, 12, 1, 23, 59),
        ),
        const BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Software Engineering 2',
          itemId: '21',
          kind: BrightspaceItemKind.quiz,
          title: 'Architecture Quiz',
        ),
      ];
      api.partialCourseIds = {'101'};

      await tap(tester, find.text('Sync coursework'));
      expect(find.text('Sync complete: imported 2 tasks.'), findsOneWidget);
      expect(
        find.text('Some coursework tools were unavailable for 1 course.'),
        findsOneWidget,
      );
      expect(find.textContaining('Last synced:'), findsOneWidget);
      expect(tasks.records, hasLength(2));

      api.partialCourseIds = {};
      api.courseworkItems = [
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Software Engineering 2',
          itemId: '11',
          kind: BrightspaceItemKind.assignment,
          title: 'Sprint 1 Prototype (Final)',
          notes: 'Submit APK and README.',
          dueAt: DateTime(2026, 12, 2, 23, 59),
        ),
        const BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Software Engineering 2',
          itemId: '21',
          kind: BrightspaceItemKind.quiz,
          title: 'Architecture Quiz',
        ),
      ];

      await tap(tester, find.text('Sync coursework'));
      expect(find.text('Sync complete: updated 1 task.'), findsOneWidget);
      expect(tasks.records, hasLength(2));

      await tap(tester, find.byTooltip('Back'));
      await tap(
        tester,
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Tasks'),
        ),
      );
      expect(find.text('Sprint 1 Prototype (Final)'), findsOneWidget);
      expect(find.byTooltip('Brightspace · Assignment'), findsOneWidget);
      expect(find.byTooltip('Brightspace · Quiz'), findsOneWidget);

      await tap(tester, find.text('Sprint 1 Prototype (Final)'));
      expect(find.text('Brightspace · Assignment'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Submit APK and README.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Submit APK and README.'), findsOneWidget);
    },
  );

  testWidgets(
    'Sync completes the existing Brightspace task and cancels its reminder',
    (tester) async {
      await connect();
      await repository.setAutoSyncEnabled(false);
      await repository.saveSelection({'101'});
      BrightspaceCourseworkItem quiz(DateTime? completedAt) =>
          BrightspaceCourseworkItem(
            courseId: '101',
            courseName: 'Software Engineering 2',
            itemId: '21',
            kind: BrightspaceItemKind.quiz,
            title: 'Architecture Quiz',
            completedAt: completedAt,
          );
      api.courseworkItems = [quiz(null)];
      await launch(tester);
      await tap(tester, find.text('Sync coursework'));
      final task = tasks.records.values.single;
      expect(task.isCompleted, isFalse);

      final completedAt = DateTime(2026, 11, 25, 10);
      api.courseworkItems = [quiz(completedAt)];
      await tap(tester, find.text('Sync coursework'));
      expect(find.text('Sync complete: updated 1 task.'), findsOneWidget);
      expect(tasks.records.keys, [task.id]);
      expect(tasks.records[task.id]?.completedAt, completedAt);
      expect(reminders.cancelledTaskIds, [task.id]);

      api.courseworkItems = [quiz(null)];
      api.completionUnavailableCourseIds = {'101'};
      await tap(tester, find.text('Sync coursework'));
      expect(
        find.text(
          'Could not check completion for some coursework. Those tasks kept their status.',
        ),
        findsOneWidget,
      );
      expect(tasks.records[task.id]?.isCompleted, isTrue);
    },
  );

  testWidgets(
    'Saving course selection auto-syncs coursework and toggle updates auto-sync state',
    (tester) async {
      api.courseworkItems = [
        const BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Software Engineering 2',
          itemId: '99',
          kind: BrightspaceItemKind.assignment,
          title: 'Auto-Imported Assignment',
        ),
      ];
      await connect();
      await launch(tester);
      await tap(tester, find.text('Manage courses'));
      await tap(tester, find.byKey(const ValueKey('course-101')));
      await tap(tester, find.text('Save courses'));

      expect(find.text('Sync complete: imported 1 task.'), findsOneWidget);
      expect(tasks.records.values.single.title, 'Auto-Imported Assignment');
      expect(scheduler.configureCalls.last, (enabled: true, hasCourses: true));

      await tap(tester, find.byKey(const Key('brightspace-auto-sync')));
      expect((await repository.readAccount())!.autoSyncEnabled, isFalse);
      expect(scheduler.configureCalls.last, (enabled: false, hasCourses: true));
    },
  );

  testWidgets('App launch auto-syncs when connected with selected courses', (
    tester,
  ) async {
    api.courseworkItems = [
      const BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: '88',
        kind: BrightspaceItemKind.quiz,
        title: 'Startup Synced Quiz',
      ),
    ];
    await connect();
    await repository.saveSelection({'101'});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          organizationRepositoryProvider.overrideWithValue(organization),
          scheduleRepositoryProvider.overrideWithValue(schedules),
          schedulesProvider.overrideWith((ref) => Stream.value(const [])),
          brightspaceRepositoryProvider.overrideWithValue(repository),
          brightspaceBrowserSessionProvider.overrideWithValue(browser),
          brightspaceSyncSchedulerProvider.overrideWithValue(scheduler),
        ],
        child: const TaskspaceApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tap(
      tester,
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Tasks'),
      ),
    );

    expect(find.text('Startup Synced Quiz'), findsOneWidget);
    expect(scheduler.configureCalls.last, (enabled: true, hasCourses: true));
  });

  testWidgets(
    'Selected Brightspace course with no coursework can be chosen when creating a custom task',
    (tester) async {
      api.courseworkItems = const [];
      await connect();
      await launch(tester);

      await tap(tester, find.text('Manage courses'));
      await tap(tester, find.byKey(const ValueKey('course-102')));
      await tap(tester, find.text('Save courses'));

      // Return to main shell and open Tasks tab.
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tap(
        tester,
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Tasks'),
        ),
      );

      await tap(tester, find.widgetWithText(FloatingActionButton, 'Add task'));
      await tester.enterText(
        find.byKey(const ValueKey('quick-task-title')),
        'Read chapter 1',
      );
      final subjectChip = find.widgetWithText(InputChip, 'Subject');
      await Scrollable.ensureVisible(tester.element(subjectChip));
      await tester.pumpAndSettle();
      await tester.tap(subjectChip);
      await tester.pumpAndSettle();

      expect(find.text('Algorithms'), findsOneWidget);
      await tester.tap(find.text('Algorithms'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('quick-task-submit')));
      await tester.pumpAndSettle();

      expect(tasks.records, hasLength(1));
      final created = tasks.records.values.single;
      expect(created.title, 'Read chapter 1');
      expect(created.subjectId, isNotNull);
      expect(
        organization.catalog.nameOf(
          OrganizationKind.subject,
          created.subjectId,
        ),
        'Algorithms',
      );
    },
  );

  testWidgets(
    'Cold app launch auto-syncs even if lastSyncedAt was just recorded',
    (tester) async {
      await connect();
      await repository.saveSelection({'101'});
      await repository.recordSync(DateTime.now());
      api.courseworkItems = [
        const BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Software Engineering 2',
          itemId: '777',
          kind: BrightspaceItemKind.assignment,
          title: 'Fresh Cold-Launch Assignment',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskRepositoryProvider.overrideWithValue(tasks),
            organizationRepositoryProvider.overrideWithValue(organization),
            scheduleRepositoryProvider.overrideWithValue(schedules),
            schedulesProvider.overrideWith((ref) => Stream.value(const [])),
            brightspaceRepositoryProvider.overrideWithValue(repository),
            brightspaceBrowserSessionProvider.overrideWithValue(browser),
            brightspaceSyncSchedulerProvider.overrideWithValue(scheduler),
            reminderSchedulerProvider.overrideWithValue(reminders),
          ],
          child: const TaskspaceApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tap(
        tester,
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Tasks'),
        ),
      );

      expect(find.text('Fresh Cold-Launch Assignment'), findsOneWidget);
    },
  );

  testWidgets(
    'Import folders card switches By type/Inbox, picks and creates folders, shows shared-folder and removed-folder states, and reconciles stale epochs',
    (tester) async {
      await connect();
      final homeworkId = await organization.create(
        OrganizationKind.folder,
        'Homework',
      );
      await launch(tester);

      // Default By type view shows lazy autoDefault labels.
      expect(find.text('Import folders'), findsOneWidget);
      expect(find.text('Assignments · Created on next sync'), findsOneWidget);
      expect(find.text('Quizzes · Created on next sync'), findsOneWidget);
      expect(
        find.text(
          'Applies to new imports. Existing tasks stay where you put them.',
        ),
        findsOneWidget,
      );

      // Pick existing Homework folder for Assignments.
      await tap(
        tester,
        find.byKey(const Key('brightspace-folder-assignments')),
      );
      expect(find.text('Assignments folder'), findsOneWidget);
      expect(
        find.text('Manage or rename folders in Organization'),
        findsOneWidget,
      );
      await tap(
        tester,
        find.byKey(Key('brightspace-folder-option-$homeworkId')),
      );
      expect(find.text('Homework'), findsOneWidget);

      // Pick the same Homework folder for Quizzes -> shows Shared folder indicator.
      await tap(tester, find.byKey(const Key('brightspace-folder-quizzes')));
      await tap(
        tester,
        find.byKey(Key('brightspace-folder-option-$homeworkId')),
      );
      expect(find.text('Homework · Shared folder'), findsNWidgets(2));

      // Inline + New folder validates blank input cleanly, then creates & selects.
      await tap(tester, find.byKey(const Key('brightspace-folder-quizzes')));
      await tap(tester, find.byKey(const Key('brightspace-folder-new-button')));
      await tap(tester, find.byKey(const Key('brightspace-folder-new-submit')));
      expect(find.text('Enter a folder name.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('brightspace-folder-new-input')),
        'Exams',
      );
      await tap(tester, find.byKey(const Key('brightspace-folder-new-submit')));
      expect(find.text('Exams'), findsOneWidget);
      expect(find.text('Homework · Shared folder'), findsNothing);

      // Deleting the bound Homework folder surfaces warning state in the card.
      await organization.delete(OrganizationKind.folder, homeworkId);
      await tester.pumpAndSettle();
      expect(find.text('Folder removed — using Inbox'), findsOneWidget);

      // Stale replaceEpoch reconciles bound folder IDs to Inbox before rendering.
      tasks.brightspaceReplaceEpoch = 1;
      final container = ProviderScope.containerOf(
        tester.element(find.byType(TaskspaceApp)),
      );
      container.invalidate(brightspaceReplaceEpochProvider);
      await tester.pumpAndSettle();
      expect(find.text('Exams'), findsNothing);
      expect(find.text('Inbox'), findsWidgets);

      // Switching to global Inbox mode hides per-kind rows cleanly.
      await tap(
        tester,
        find.descendant(
          of: find.byKey(const Key('brightspace-import-folders-mode')),
          matching: find.text('Inbox'),
        ),
      );
      expect(
        find.byKey(const Key('brightspace-folder-assignments')),
        findsNothing,
      );
      expect(
        (await repository.readAccount())!.importFolders.mode,
        BrightspaceImportFolderMode.inbox,
      );
    },
  );
}
