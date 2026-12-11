import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:taskspace/app/app.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/data/repositories/brightspace_repository.dart';
import 'package:taskspace/data/repositories/preferences_repository.dart';
import 'package:taskspace/data/services/taskspace_mutex.dart';
import 'package:taskspace/domain/models/app_preferences.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/ui/features/brightspace/view_models/brightspace_providers.dart';
import 'package:taskspace/ui/features/organization/view_models/organization_providers.dart';
import 'package:taskspace/ui/features/settings/view_models/settings_providers.dart';

import '../../../support/brightspace_fakes.dart';
import '../../../support/fake_backup_services.dart';
import '../../../support/fake_home_widget_updater.dart';
import '../../../support/fake_reminder_scheduler.dart';
import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_preferences_repository.dart';
import '../../../support/memory_schedule_repository.dart';
import '../../../support/memory_task_repository.dart';

class _AsyncYieldMutex implements TaskspaceMutex {
  final InMemoryTaskspaceMutex _inner = InMemoryTaskspaceMutex();

  @override
  Future<T> synchronized<T>(Future<T> Function() action) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return _inner.synchronized(action);
  }
}

class _DelayedPreferencesRepository extends MemoryPreferencesRepository {
  _DelayedPreferencesRepository(this._diskPrefs, this._gate);

  final AppPreferences _diskPrefs;
  final Completer<void> _gate;

  @override
  Future<AppPreferences> load({bool forceRefresh = false}) async {
    await _gate.future;
    await save(_diskPrefs);
    return current;
  }
}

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
      reminderScheduler.exactAlarmsAllowed = false;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Notifications are off in Android settings'),
        findsNothing,
      );
      expect(
        find.textContaining('Exact alarms are off in Android settings'),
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

  testWidgets(
    'Settings default lead-time bottom sheets update preferences and trigger resyncAll cleanly at 2.0x text scale',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final mathId = await organization.create(
        OrganizationKind.subject,
        'Math',
      );
      final futureDue = DateTime.now().add(const Duration(days: 5));
      final inheritedTaskId = await tasks.createTask(
        TaskDraft(title: 'Default Task', dueAt: futureDue),
      );
      final customTaskId = await tasks.createTask(
        TaskDraft(
          title: 'Custom Task',
          dueAt: futureDue,
          reminderMinutesBefore: 15,
        ),
      );
      final createdScheduleIds = await schedules.createSchedules([
        ClassScheduleDraft(
          subjectId: mathId,
          day: Weekday.monday,
          startMinutes: 9 * 60,
          endMinutes: 10 * 60,
        ),
        ClassScheduleDraft(
          subjectId: mathId,
          day: Weekday.tuesday,
          startMinutes: 10 * 60,
          endMinutes: 11 * 60,
          reminderMinutesBefore: 10,
        ),
      ]);
      final inheritedClassId = createdScheduleIds[0];
      final customClassId = createdScheduleIds[1];

      await launchSettings(tester);

      // Scroll to default task reminder picker row and change 1 day before -> 1 hour before -> Manual only.
      final taskRow = find.byKey(const Key('settings-default-task-reminder'));
      await tester.scrollUntilVisible(
        taskRow,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await Scrollable.ensureVisible(tester.element(taskRow), alignment: 0.3);
      await tester.pumpAndSettle();
      expect(find.text('1 day before'), findsOneWidget);

      Future<void> tapSheetOption(String label) async {
        final option = find.text(label);
        if (option.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            option,
            120,
            scrollable: find.byType(Scrollable).last,
          );
        }
        await Scrollable.ensureVisible(
          tester.element(option.last),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(option.last);
        await tester.pumpAndSettle();
      }

      await tester.tap(taskRow);
      await tester.pumpAndSettle();
      await tapSheetOption('2 days before');
      expect(preferences.current.defaultTaskReminderMinutes, 2880);
      expect(reminderScheduler.activeTaskOffsets, {
        inheritedTaskId: 2880,
        customTaskId: 15,
      });
      expect(reminderScheduler.activeTaskDeadlineIds, {
        inheritedTaskId,
        customTaskId,
      });

      await tester.tap(taskRow);
      await tester.pumpAndSettle();
      await tapSheetOption('None');
      expect(preferences.current.defaultTaskReminderMinutes, isNull);
      // None = At deadline only for inherited task, custom task retains early + deadline.
      expect(reminderScheduler.activeTaskOffsets, {
        inheritedTaskId: 0,
        customTaskId: 15,
      });
      expect(reminderScheduler.activeTaskDeadlineIds, {customTaskId});

      // Change default class lead time: 15 minutes before -> 30 minutes before -> Manual only.
      final classRow = find.byKey(const Key('settings-default-class-reminder'));
      await tester.scrollUntilVisible(
        classRow,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await Scrollable.ensureVisible(tester.element(classRow), alignment: 0.3);
      await tester.pumpAndSettle();

      await tester.tap(classRow);
      await tester.pumpAndSettle();
      await tapSheetOption('30 minutes before');
      expect(preferences.current.defaultClassReminderMinutes, 30);
      expect(reminderScheduler.activeScheduleOffsets, {
        inheritedClassId: 30,
        customClassId: 10,
      });

      await tester.tap(classRow);
      await tester.pumpAndSettle();
      await tapSheetOption('Manual only');
      expect(preferences.current.defaultClassReminderMinutes, isNull);
      expect(reminderScheduler.activeScheduleOffsets, {customClassId: 10});
      expect(
        reminderScheduler.cancelledScheduleIds,
        contains(inheritedClassId),
      );
      expect(tester.takeException(), isNull);
    },
  );

  test('Delayed disk FilePreferencesRepository.load() hydration prevents startup resyncAll from arming disabled reminders and protects concurrent saves', () async {
    final tempDir = await Directory.systemTemp.createTemp('prefs_hydrate_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final prefsFile = File(p.join(tempDir.path, 'app_preferences.json'));
    await prefsFile.writeAsString(
      jsonEncode(
        AppPreferences.defaults
            .copyWith(
              taskRemindersEnabled: false,
              clearDefaultClassReminder: true,
            )
            .toJson(),
      ),
    );

    final dirGate = Completer<Directory>();
    final filePrefs = FilePreferencesRepository(
      directoryProvider: () => dirGate.future,
    );
    addTearDown(filePrefs.close);

    // Concurrent load() callers must both await the real disk read.
    final load1 = filePrefs.load();
    final load2 = filePrefs.load();
    dirGate.complete(tempDir);
    final results = await Future.wait([load1, load2]);
    expect(results[0].taskRemindersEnabled, isFalse);
    expect(results[1].taskRemindersEnabled, isFalse);
    expect(results[0].defaultClassReminderMinutes, isNull);

    // Save generation guard: a concurrent save must not be clobbered by an in-flight forceRefresh load.
    final slowDirGate = Completer<Directory>();
    var calls = 0;
    final racePrefs = FilePreferencesRepository(
      directoryProvider: () {
        calls++;
        return calls == 1 ? slowDirGate.future : Future.value(tempDir);
      },
    );
    addTearDown(racePrefs.close);
    final staleLoad = racePrefs.load(forceRefresh: true);
    await racePrefs.save(
      AppPreferences.defaults.copyWith(defaultTaskReminderMinutes: 60),
    );
    slowDirGate.complete(tempDir);
    final afterRace = await staleLoad;
    expect(afterRace.defaultTaskReminderMinutes, 60);
    expect((await racePrefs.load()).defaultTaskReminderMinutes, 60);
  });

  testWidgets(
    'TaskspaceApp startup resyncAll awaits delayed preferences hydration before scheduling',
    (tester) async {
      final gate = Completer<void>();
      final delayedPrefs = _DelayedPreferencesRepository(
        AppPreferences.defaults.copyWith(taskRemindersEnabled: false),
        gate,
      );
      addTearDown(delayedPrefs.close);
      final futureDue = DateTime.now().add(const Duration(days: 3));
      await tasks.createTask(
        TaskDraft(title: 'Hydration Task', dueAt: futureDue),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskRepositoryProvider.overrideWithValue(tasks),
            organizationRepositoryProvider.overrideWithValue(organization),
            scheduleRepositoryProvider.overrideWithValue(schedules),
            preferencesRepositoryProvider.overrideWithValue(delayedPrefs),
            brightspaceRepositoryProvider.overrideWithValue(brightspace),
            brightspaceSyncSchedulerProvider.overrideWithValue(
              FakeBrightspaceSyncScheduler(),
            ),
            reminderSchedulerProvider.overrideWithValue(reminderScheduler),
            homeWidgetUpdaterProvider.overrideWithValue(widgetUpdater),
          ],
          child: const TaskspaceApp(),
        ),
      );
      await tester.pump();
      // While disk load is still pending, startup resyncAll must NOT have scheduled anything yet.
      expect(reminderScheduler.activeTaskOffsets, isEmpty);
      expect(reminderScheduler.resyncCount, 0);

      gate.complete();
      await tester.pumpAndSettle();
      // Once disk load resolves with taskRemindersEnabled: false, resyncAll runs and leaves alarms empty.
      expect(reminderScheduler.resyncCount, 1);
      expect(reminderScheduler.activeTaskOffsets, isEmpty);
    },
  );

  test('Subject rename respects classRemindersEnabled and defaultClassReminderMinutes', () async {
    final mathId = await organization.create(OrganizationKind.subject, 'Math');
    final ids = await schedules.createSchedules([
      ClassScheduleDraft(
        subjectId: mathId,
        day: Weekday.wednesday,
        startMinutes: 11 * 60,
        endMinutes: 12 * 60,
        reminderMinutesBefore: null,
      ),
    ]);
    final classId = ids.single;

    final container = ProviderContainer(
      overrides: [
        taskRepositoryProvider.overrideWithValue(tasks),
        organizationRepositoryProvider.overrideWithValue(organization),
        scheduleRepositoryProvider.overrideWithValue(schedules),
        preferencesRepositoryProvider.overrideWithValue(preferences),
        reminderSchedulerProvider.overrideWithValue(reminderScheduler),
        homeWidgetUpdaterProvider.overrideWithValue(widgetUpdater),
      ],
    );
    addTearDown(container.dispose);

    // When class reminders are disabled, renaming subject cancels instead of scheduling.
    await container
        .read(settingsActionsProvider.notifier)
        .setClassRemindersEnabled(false);
    reminderScheduler.cancelledScheduleIds.clear();
    await container
        .read(organizationActionsProvider.notifier)
        .save(OrganizationKind.subject, 'Linear Algebra', id: mathId);
    expect(reminderScheduler.activeScheduleOffsets, isEmpty);
    expect(reminderScheduler.cancelledScheduleIds, contains(classId));

    // When class reminders are enabled with 30m default, renaming schedules with 30m.
    await container
        .read(settingsActionsProvider.notifier)
        .setClassRemindersEnabled(true);
    await container
        .read(settingsActionsProvider.notifier)
        .setDefaultClassReminderMinutes(30);
    await container
        .read(organizationActionsProvider.notifier)
        .save(OrganizationKind.subject, 'Applied Linear Algebra', id: mathId);
    expect(reminderScheduler.activeScheduleOffsets[classId], 30);
    expect(
      reminderScheduler.syncedSchedules.last.subjectName,
      'Applied Linear Algebra',
    );
  });

  testWidgets(
    'Settings Import handles async mutex delay and BOM-prefixed file in Replace mode',
    (tester) async {
      await tasks.createTask(const TaskDraft(title: 'Saved Task'));
      final exportedJson = (await backupRepository.exportBackup())
          .toJsonString();
      await tasks.createTask(const TaskDraft(title: 'Temporary Task'));

      final asyncMutex = _AsyncYieldMutex();
      final asyncBrightspace = BrightspaceRepository(
        api: api,
        storage: MemoryBrightspaceStorage(),
        mutex: asyncMutex,
      );
      fileService.nextPickContent = '\uFEFF$exportedJson';

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskRepositoryProvider.overrideWithValue(tasks),
            organizationRepositoryProvider.overrideWithValue(organization),
            scheduleRepositoryProvider.overrideWithValue(schedules),
            backupRepositoryProvider.overrideWithValue(backupRepository),
            backupFileServiceProvider.overrideWithValue(fileService),
            preferencesRepositoryProvider.overrideWithValue(preferences),
            brightspaceMutexProvider.overrideWithValue(asyncMutex),
            remindersMutexProvider.overrideWithValue(asyncMutex),
            brightspaceRepositoryProvider.overrideWithValue(asyncBrightspace),
            brightspaceSyncSchedulerProvider.overrideWithValue(
              FakeBrightspaceSyncScheduler(),
            ),
            reminderSchedulerProvider.overrideWithValue(reminderScheduler),
            homeWidgetUpdaterProvider.overrideWithValue(widgetUpdater),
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

      await tester.scrollUntilVisible(
        find.text('Import'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await Scrollable.ensureVisible(
        tester.element(find.text('Import')),
        alignment: 0.3,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Choose backup file'));
      await tester.pumpAndSettle();
      expect(find.textContaining('File ready (1 tasks'), findsOneWidget);

      await tester.tap(find.text('Replace current planner data'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await tester.pumpAndSettle();
      expect(find.text('Replace current data?'), findsOneWidget);

      await tester.tap(find.text('Replace data'));
      await tester.pumpAndSettle();

      expect(
        find.text('Restored 1 tasks, 0 classes, and 0 groups.'),
        findsOneWidget,
      );
      expect(tasks.records.values.map((t) => t.title), ['Saved Task']);
    },
  );
}
