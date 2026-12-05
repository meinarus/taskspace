import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskspace/app/app.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/data/repositories/brightspace_repository.dart';
import 'package:taskspace/domain/models/app_preferences.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/reminder.dart';
import 'package:taskspace/domain/models/task_organization.dart';

import '../../../support/brightspace_fakes.dart';
import '../../../support/fake_reminder_scheduler.dart';
import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_preferences_repository.dart';
import '../../../support/memory_schedule_repository.dart';
import '../../../support/memory_task_repository.dart';

void main() {
  late MemoryTaskRepository tasks;
  late MemoryOrganizationRepository organization;
  late MemoryScheduleRepository schedules;
  late MemoryPreferencesRepository preferences;
  late FakeBrightspaceApi api;
  late BrightspaceRepository brightspace;
  late FakeReminderScheduler reminderScheduler;

  setUp(() {
    tasks = MemoryTaskRepository();
    organization = MemoryOrganizationRepository();
    schedules = MemoryScheduleRepository(organization);
    preferences = MemoryPreferencesRepository();
    api = FakeBrightspaceApi();
    brightspace = BrightspaceRepository(
      api: api,
      storage: MemoryBrightspaceStorage(),
    );
    reminderScheduler = FakeReminderScheduler();
  });

  tearDown(() async {
    api.close();
    await preferences.close();
    await schedules.close();
    await organization.close();
    await tasks.close();
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.pumpAndSettle();
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> launchClasses(
    WidgetTester tester, {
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
          preferencesRepositoryProvider.overrideWithValue(preferences),
          reminderSchedulerProvider.overrideWithValue(reminderScheduler),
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
    await tap(
      tester,
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Schedule'),
      ),
    );
    await tap(tester, find.text('Classes'));
  }

  testWidgets(
    'Shows empty state, creates multi-day class with inline subject, edits, and deletes',
    (tester) async {
      await launchClasses(tester);
      expect(find.text('No classes scheduled yet'), findsOneWidget);

      await tap(tester, find.text('Add class').first);
      // Submitting without a subject shows validation without saving.
      await tap(tester, find.text('Save'));
      expect(find.text('Select a subject.'), findsOneWidget);
      expect(schedules.records, isEmpty);

      await tap(tester, find.text('New subject'));
      await tester.enterText(find.byType(TextFormField).last, 'Algorithms');
      await tap(tester, find.text('Save').last);

      // Default day is Monday; also select Wednesday.
      await tap(tester, find.byKey(const ValueKey('schedule-day-wednesday')));
      await tester.enterText(
        find.byKey(const ValueKey('schedule-location')),
        'Room 402',
      );
      await tap(tester, find.text('Save'));

      expect(schedules.records, hasLength(2));
      expect(find.text('Monday'), findsOneWidget);
      expect(find.text('Wednesday'), findsOneWidget);
      expect(find.text('Algorithms'), findsNWidgets(2));
      expect(find.text('Room 402'), findsNWidgets(2));

      // Edit Wednesday entry to Friday and new location.
      await tap(tester, find.text('Algorithms').last);
      await tap(tester, find.byKey(const ValueKey('schedule-day-friday')));
      await tester.enterText(
        find.byKey(const ValueKey('schedule-location')),
        'Lab 105',
      );
      await tap(tester, find.text('Save'));

      expect(find.text('Wednesday'), findsNothing);
      expect(find.text('Friday'), findsOneWidget);
      expect(find.text('Lab 105'), findsOneWidget);

      // Delete Friday entry (cancel first, then confirm).
      await tap(tester, find.text('Algorithms').last);
      await tap(tester, find.byTooltip('Delete class'));
      await tap(tester, find.widgetWithText(TextButton, 'Cancel'));
      expect(schedules.records, hasLength(2));

      await tap(tester, find.byTooltip('Delete class'));
      await tap(tester, find.widgetWithText(FilledButton, 'Delete'));
      expect(schedules.records, hasLength(1));
      expect(find.text('Friday'), findsNothing);
    },
  );

  testWidgets(
    'Rejects invalid time range when end time is not after start time',
    (tester) async {
      await organization.create(OrganizationKind.subject, 'Physics');
      await launchClasses(tester);
      await tap(tester, find.text('Add class').first);

      await tap(tester, find.byType(DropdownButtonFormField<int>));
      await tap(tester, find.text('Physics').last);

      // Pick start time 11:00 AM while end time is 10:30 AM.
      await tap(tester, find.byKey(const Key('schedule-start-time')));
      await tap(tester, find.byTooltip('Switch to text input mode'));
      final timeFields = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(timeFields.first, '11');
      await tester.enterText(timeFields.last, '00');
      await tap(tester, find.text('OK'));

      await tap(tester, find.text('Save'));
      expect(find.text('End time must be after start time.'), findsOneWidget);
      expect(schedules.records, isEmpty);
    },
  );

  testWidgets('Schedule screens fit a narrow screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final math = await organization.create(
      OrganizationKind.subject,
      'Software Engineering 2 Lecture and Lab',
    );
    await schedules.createSchedules([
      ClassScheduleDraft(
        subjectId: math,
        day: Weekday.monday,
        startMinutes: 9 * 60,
        endMinutes: 10 * 60 + 30,
        location: 'Engineering Building Room 204',
      ),
    ]);

    await launchClasses(tester, largeText: true);
    expect(find.text('Software Engineering 2 Lecture and Lab'), findsOneWidget);
    await tap(tester, find.text('Software Engineering 2 Lecture and Lab'));
    expect(find.text('Edit class'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Configures class schedule reminder, displays it, and syncs or cancels notifications',
    (tester) async {
      await organization.create(OrganizationKind.subject, 'Operating Systems');
      await launchClasses(tester);
      await tap(tester, find.text('Add class').first);

      await tap(tester, find.byType(DropdownButtonFormField<int>));
      await tap(tester, find.text('Operating Systems').last);

      await tap(tester, find.byKey(const ValueKey('schedule-reminder-15')));
      await tap(tester, find.text('Save'));

      expect(schedules.records, hasLength(1));
      expect(schedules.records.values.single.reminderMinutesBefore, 15);
      expect(find.text('15m'), findsOneWidget);
      expect(reminderScheduler.syncedSchedules, hasLength(1));
      expect(
        reminderScheduler.syncedSchedules.single.reminderMinutesBefore,
        15,
      );

      await tap(tester, find.text('Operating Systems'));
      await tap(tester, find.byKey(const ValueKey('schedule-reminder-off')));
      await tap(tester, find.text('Save'));

      expect(
        schedules.records.values.single.reminderMinutesBefore,
        reminderMutedSentinel,
      );
      expect(find.text('15m'), findsNothing);
      expect(find.text('-1m'), findsNothing);
      expect(
        reminderScheduler.syncedSchedules.last.reminderMinutesBefore,
        reminderMutedSentinel,
      );

      await tap(tester, find.text('Operating Systems'));
      await tap(tester, find.byTooltip('Delete class'));
      await tap(tester, find.text('Delete'));

      expect(schedules.records, isEmpty);
      expect(reminderScheduler.cancelledScheduleIds, hasLength(1));
    },
  );

  testWidgets(
    'ClassScheduleFormScreen 3-state reminder selector handles Manual only global default, custom non-preset backup offsets, and never renders -1m on cards',
    (tester) async {
      final mathId = await organization.create(
        OrganizationKind.subject,
        'Calculus',
      );
      await schedules.createSchedules([
        ClassScheduleDraft(
          subjectId: mathId,
          day: Weekday.monday,
          startMinutes: 9 * 60,
          endMinutes: 10 * 60,
          reminderMinutesBefore: 20, // Non-preset custom offset from backup
        ),
        ClassScheduleDraft(
          subjectId: mathId,
          day: Weekday.tuesday,
          startMinutes: 10 * 60,
          endMinutes: 11 * 60,
          reminderMinutesBefore: reminderMutedSentinel,
        ),
      ]);
      await preferences.save(
        AppPreferences.defaults.copyWith(clearDefaultClassReminder: true),
      );

      await launchClasses(tester);
      // Custom 20m pill renders, while muted (-1) never renders '-1m'.
      expect(find.text('20m'), findsOneWidget);
      expect(find.text('-1m'), findsNothing);

      // Edit the custom 20m class -> shows 20m chip selected and 'Default (Manual only)'.
      await tap(tester, find.text('20m'));
      expect(find.text('Default (Manual only)'), findsOneWidget);
      expect(find.text('20 minutes before'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('schedule-reminder-20')),
        findsOneWidget,
      );

      // Switching to Default (Manual only) persists null and shows clear subtitle.
      await tap(
        tester,
        find.byKey(const ValueKey('schedule-reminder-default')),
      );
      expect(find.text('Off (Manual only in Settings)'), findsOneWidget);
      await tap(tester, find.text('Save'));
      expect(
        schedules.records.values
            .singleWhere((e) => e.day == Weekday.monday)
            .reminderMinutesBefore,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
