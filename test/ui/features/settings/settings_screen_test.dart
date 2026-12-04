import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskspace/app/app.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/data/repositories/brightspace_repository.dart';
import 'package:taskspace/domain/models/app_preferences.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/ui/features/brightspace/view_models/brightspace_providers.dart';

import '../../../support/brightspace_fakes.dart';
import '../../../support/fake_backup_services.dart';
import '../../../support/fake_home_widget_updater.dart';
import '../../../support/fake_reminder_scheduler.dart';
import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_preferences_repository.dart';
import '../../../support/memory_schedule_repository.dart';
import '../../../support/memory_task_repository.dart';

void main() {
  late MemoryTaskRepository tasks;
  late MemoryOrganizationRepository organization;
  late MemoryScheduleRepository schedules;
  late MemoryBackupRepository backupRepository;
  late FakeBackupFileService fileService;
  late MemoryPreferencesRepository preferences;
  late FakeBrightspaceApi api;
  late BrightspaceRepository brightspace;
  late FakeReminderScheduler reminderScheduler;
  late FakeHomeWidgetUpdater widgetUpdater;

  setUp(() {
    tasks = MemoryTaskRepository();
    organization = MemoryOrganizationRepository();
    schedules = MemoryScheduleRepository(organization);
    backupRepository = MemoryBackupRepository(
      tasks: tasks,
      organization: organization,
      schedules: schedules,
    );
    fileService = FakeBackupFileService();
    preferences = MemoryPreferencesRepository();
    api = FakeBrightspaceApi();
    brightspace = BrightspaceRepository(
      api: api,
      storage: MemoryBrightspaceStorage(),
    );
    reminderScheduler = FakeReminderScheduler();
    widgetUpdater = FakeHomeWidgetUpdater();
  });

  tearDown(() async {
    api.close();
    await preferences.close();
    await widgetUpdater.close();
    await schedules.close();
    await organization.close();
    await tasks.close();
  });

  Future<void> launchSettings(
    WidgetTester tester, {
    bool largeText = false,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          organizationRepositoryProvider.overrideWithValue(organization),
          scheduleRepositoryProvider.overrideWithValue(schedules),
          backupRepositoryProvider.overrideWithValue(backupRepository),
          backupFileServiceProvider.overrideWithValue(fileService),
          preferencesRepositoryProvider.overrideWithValue(preferences),
          brightspaceRepositoryProvider.overrideWithValue(brightspace),
          brightspaceSyncSchedulerProvider.overrideWithValue(
            FakeBrightspaceSyncScheduler(),
          ),
          reminderSchedulerProvider.overrideWithValue(reminderScheduler),
          homeWidgetUpdaterProvider.overrideWithValue(widgetUpdater),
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
        matching: find.text('Settings'),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Switches theme, toggles reminder preferences, exports and merges pasted backup JSON',
    (tester) async {
      final mathId = await organization.create(
        OrganizationKind.subject,
        'Math',
      );
      await tasks.createTask(
        TaskDraft(
          title: 'Local Task',
          dueAt: DateTime(2026, 11, 25, 17),
          doAt: DateTime(2026, 11, 24),
          subjectId: mathId,
          reminderMinutesBefore: 15,
        ),
      );
      await schedules.createSchedules([
        ClassScheduleDraft(
          subjectId: mathId,
          day: Weekday.monday,
          startMinutes: 9 * 60,
          endMinutes: 10 * 60,
          reminderMinutesBefore: 15,
        ),
      ]);

      await launchSettings(tester);

      // Theme switching persists preference.
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(preferences.current.themePreference, AppThemePreference.dark);

      // Toggle Task reminders OFF cancels scheduled task reminder.
      await tester.scrollUntilVisible(
        find.text('Task reminders'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await Scrollable.ensureVisible(
        tester.element(find.text('Task reminders')),
        alignment: 0.3,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Task reminders'));
      await tester.pumpAndSettle();
      expect(preferences.current.taskRemindersEnabled, isFalse);
      expect(reminderScheduler.cancelledTaskIds, isNotEmpty);

      // Export backup via dialog saves JSON file.
      await tester.scrollUntilVisible(
        find.text('Export'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await Scrollable.ensureVisible(
        tester.element(find.text('Export')),
        alignment: 0.3,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();
      expect(find.text('Export backup'), findsOneWidget);
      await tester.tap(find.text('Save file'));
      await tester.pumpAndSettle();
      expect(fileService.savedContent, contains('Local Task'));
      final exportedJson = fileService.savedContent!;

      // Add another task, then merge a backup containing a new task via pasted JSON.
      await tasks.createTask(const TaskDraft(title: 'Second Local Task'));
      await tester.pumpAndSettle();
      final mergedPayload = exportedJson.replaceAll(
        'Local Task',
        'Merged Backup Task',
      );

      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      expect(find.text('Merge with current data'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('import-backup-json')),
        mergedPayload,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await tester.pumpAndSettle();

      expect(
        tasks.records.values.map((t) => t.title),
        containsAll(['Local Task', 'Second Local Task', 'Merged Backup Task']),
      );
    },
  );

  testWidgets(
    'Brightspace URL dialog closes cleanly without controller errors',
    (tester) async {
      await launchSettings(tester);
      await tester.tap(find.text('Connect Brightspace'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('settings-brightspace-url')),
        'https://school.brightspace.com',
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Brightspace address'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Brightspace card in Settings displays live syncing state and sync summary',
    (tester) async {
      await brightspace.connect('https://school.example', testCredentials);
      await brightspace.saveSelection({'101'});
      api.courseworkItems = [
        const BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Software Engineering 2',
          itemId: '301',
          kind: BrightspaceItemKind.assignment,
          title: 'Lab 5',
        ),
      ];

      await launchSettings(tester);
      // Cold launch auto-sync imported 1 task and shows summary in Settings card.
      expect(find.textContaining('Synced 1 new'), findsOneWidget);

      // While auto-sync is in progress, card shows progress bar and syncing text.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(TaskspaceApp)),
      );
      container.read(brightspaceAutoSyncingProvider.notifier).setSyncing(true);
      await tester.pump();
      expect(find.text('Syncing coursework…'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      container.read(brightspaceAutoSyncingProvider.notifier).setSyncing(false);
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );

  testWidgets('Settings screen fits a narrow screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await launchSettings(tester, largeText: true);
    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Settings shows state-aware Brightspace CTA, slim Organization row, conditional Reconnect alerts, and blocked notification banner',
    (tester) async {
      reminderScheduler.notificationsEnabled = false;
      await launchSettings(tester);

      // Disconnected: Reconnect alerts hidden, slim Organization row visible, blocked banner shown.
      expect(find.text('Subjects, folders & tags'), findsOneWidget);
      expect(find.text('0 subjects · 0 folders · 0 tags'), findsOneWidget);
      expect(find.text('Reconnect alerts'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Open settings'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.textContaining('Notifications are off in Android settings'),
        findsOneWidget,
      );
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(reminderScheduler.openNotificationSettingsCount, 1);

      // Simulate enabling OS notifications and resuming the app.
      reminderScheduler.notificationsEnabled = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Notifications are off in Android settings'),
        findsNothing,
      );

      // Connect Brightspace with no courses selected -> CTA is "Choose courses",
      // no duplicate chevron icon button, and Reconnect alerts becomes visible.
      await brightspace.connect('https://school.example', testCredentials);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(TaskspaceApp)),
      );
      container.invalidate(brightspaceAccountProvider);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Choose courses'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Choose courses'), findsOneWidget);
      expect(find.byTooltip('Manage Brightspace'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Reconnect alerts'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Reconnect alerts'), findsOneWidget);

      // Mark session expired -> CTA switches to "Reconnect".
      api.failure = const BrightspaceException(BrightspaceFailure.expired);
      try {
        await brightspace.refreshCourses();
      } catch (_) {}
      container.invalidate(brightspaceAccountProvider);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Reconnect'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Reconnect'), findsOneWidget);
    },
  );
}
