import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/data/database/app_database.dart';
import 'package:taskspace/data/repositories/backup_repository.dart';
import 'package:taskspace/data/repositories/brightspace_repository.dart';
import 'package:taskspace/data/repositories/drift_organization_repository.dart';
import 'package:taskspace/data/repositories/drift_schedule_repository.dart';
import 'package:taskspace/data/repositories/drift_task_repository.dart';
import 'package:taskspace/data/repositories/preferences_repository.dart';
import 'package:taskspace/data/services/brightspace_api.dart';
import 'package:taskspace/data/services/brightspace_background_sync.dart';
import 'package:taskspace/data/services/brightspace_sync_scheduler.dart';
import 'package:taskspace/data/services/taskspace_mutex.dart';
import 'package:taskspace/domain/models/app_preferences.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';
import 'package:taskspace/domain/models/planner_backup.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/reminder.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/ui/features/backup/view_models/backup_providers.dart';
import 'package:taskspace/ui/features/brightspace/view_models/brightspace_providers.dart';
import 'package:taskspace/ui/features/home/view_models/home_overview_providers.dart';
import 'package:taskspace/ui/features/planner/view_models/planner_providers.dart';
import 'package:taskspace/ui/features/schedule/view_models/schedule_providers.dart';
import 'package:taskspace/ui/features/settings/view_models/settings_providers.dart';
import 'package:taskspace/ui/features/tasks/view_models/task_providers.dart';

import '../../../support/brightspace_fakes.dart';
import '../../../support/fake_home_widget_updater.dart';
import '../../../support/fake_reminder_scheduler.dart';
import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_preferences_repository.dart';
import '../../../support/memory_task_repository.dart';

class _PausableBrightspaceApi extends FakeBrightspaceApi {
  Completer<void>? fetchStarted;
  Completer<void>? allowFetchFinish;

  @override
  Future<BrightspaceCourseworkResult> loadCoursework(
    String origin,
    String leVersion,
    BrightspaceCredentials credentials,
    List<BrightspaceCourse> courses, {
    required String userId,
  }) async {
    fetchStarted?.complete();
    final gate = allowFetchFinish;
    if (gate != null) {
      await gate.future;
    }
    return super.loadCoursework(
      origin,
      leVersion,
      credentials,
      courses,
      userId: userId,
    );
  }
}

class _ThrowingBrightspaceSyncScheduler implements BrightspaceSyncScheduler {
  @override
  Future<void> configure({required bool enabled, required bool hasCourses}) =>
      Future.error(PlatformException(code: 'workmanager_error'));

  @override
  Future<void> cancel() =>
      Future.error(PlatformException(code: 'workmanager_error'));
}

void main() {
  test('Login validates before saving, cancellation leaves the previous connection intact, and reconnect preserves choices', () async {
    final storage = MemoryBrightspaceStorage();
    final api = FakeBrightspaceApi();
    final repository = BrightspaceRepository(api: api, storage: storage);
    final tasks = MemoryTaskRepository();
    final organization = MemoryOrganizationRepository();
    final scheduler = FakeBrightspaceSyncScheduler();
    addTearDown(tasks.close);
    addTearDown(organization.close);
    final container = ProviderContainer(
      overrides: [
        brightspaceRepositoryProvider.overrideWithValue(repository),
        taskRepositoryProvider.overrideWithValue(tasks),
        organizationRepositoryProvider.overrideWithValue(organization),
        brightspaceSyncSchedulerProvider.overrideWithValue(scheduler),
        brightspaceBrowserSessionProvider.overrideWithValue(
          FakeBrightspaceBrowserSession(),
        ),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(api.close);
    final actions = container.read(brightspaceActionsProvider.notifier);
    expect(await actions.finishLogin('https://school.example'), isTrue);
    await actions.saveSelection({'101'});
    final original = storage.value;
    // Opening and dismissing the login page does not call finishLogin.
    expect((await repository.readAccount())!.selectedCourseIds, {'101'});
    api.failure = const BrightspaceException(BrightspaceFailure.network);
    expect(await actions.finishLogin('https://school.example'), isFalse);
    expect(storage.value, original);
    api.failure = const BrightspaceException(BrightspaceFailure.expired);
    expect(await actions.refresh(), isFalse);
    expect((await repository.readAccount())!.needsReconnect, isTrue);
    api.failure = null;
    expect(await actions.finishLogin('https://school.example'), isTrue);
    expect((await repository.readAccount())!.selectedCourseIds, {'101'});
    expect((await repository.readAccount())!.needsReconnect, isFalse);
    expect(container.read(brightspaceActionsProvider).hasError, isFalse);
  });

  test(
    'Coursework sync imports and updates without duplicates and sets summary',
    () async {
      final storage = MemoryBrightspaceStorage();
      final api = FakeBrightspaceApi();
      final repository = BrightspaceRepository(api: api, storage: storage);
      final tasks = MemoryTaskRepository();
      final organization = MemoryOrganizationRepository();
      final scheduler = FakeBrightspaceSyncScheduler();
      addTearDown(tasks.close);
      addTearDown(organization.close);
      final container = ProviderContainer(
        overrides: [
          brightspaceRepositoryProvider.overrideWithValue(repository),
          taskRepositoryProvider.overrideWithValue(tasks),
          organizationRepositoryProvider.overrideWithValue(organization),
          brightspaceSyncSchedulerProvider.overrideWithValue(scheduler),
          brightspaceBrowserSessionProvider.overrideWithValue(
            FakeBrightspaceBrowserSession(),
          ),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(api.close);

      final actions = container.read(brightspaceActionsProvider.notifier);
      await actions.finishLogin('https://school.example');
      await actions.saveSelection({'101'});
      api.courseworkItems = [
        const BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Software Engineering 2',
          itemId: '11',
          kind: BrightspaceItemKind.assignment,
          title: 'Milestone 4',
        ),
      ];

      final first = await actions.syncCoursework();
      expect(first, isNotNull);
      expect(first!.importedCount, 1);
      expect(first.updatedCount, 0);
      expect(tasks.records, hasLength(1));

      api.courseworkItems = [
        const BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Software Engineering 2',
          itemId: '11',
          kind: BrightspaceItemKind.assignment,
          title: 'Milestone 4 Updated',
        ),
      ];
      final second = await actions.syncCoursework();
      expect(second!.importedCount, 0);
      expect(second.updatedCount, 1);
      expect(tasks.records, hasLength(1));
      expect(tasks.records.values.single.title, 'Milestone 4 Updated');
      expect((await repository.readAccount())!.lastSyncedAt, isNotNull);
    },
  );

  test('Auto-sync respects interval throttle, toggle, scheduler, and quiet failures', () async {
    final storage = MemoryBrightspaceStorage();
    final api = FakeBrightspaceApi();
    final repository = BrightspaceRepository(api: api, storage: storage);
    final tasks = MemoryTaskRepository();
    final organization = MemoryOrganizationRepository();
    final scheduler = FakeBrightspaceSyncScheduler();
    addTearDown(tasks.close);
    addTearDown(organization.close);
    final container = ProviderContainer(
      overrides: [
        brightspaceRepositoryProvider.overrideWithValue(repository),
        taskRepositoryProvider.overrideWithValue(tasks),
        organizationRepositoryProvider.overrideWithValue(organization),
        brightspaceSyncSchedulerProvider.overrideWithValue(scheduler),
        brightspaceBrowserSessionProvider.overrideWithValue(
          FakeBrightspaceBrowserSession(),
        ),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(api.close);

    final actions = container.read(brightspaceActionsProvider.notifier);
    await actions.finishLogin('https://school.example');
    expect(scheduler.configureCalls.last, (enabled: true, hasCourses: false));

    await actions.saveSelection({'101'});
    expect(scheduler.configureCalls.last, (enabled: true, hasCourses: true));

    api.courseworkItems = [
      const BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: '11',
        kind: BrightspaceItemKind.assignment,
        title: 'Initial Task',
      ),
    ];
    final initial = await actions.autoSync();
    expect(initial?.importedCount, 1);

    // Subsequent auto-sync within cooldown is throttled unless forced.
    api.courseworkItems = [
      const BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: '11',
        kind: BrightspaceItemKind.assignment,
        title: 'Updated Task',
      ),
    ];
    expect(await actions.autoSync(), isNull);
    expect(tasks.records.values.single.title, 'Initial Task');

    final forced = await actions.autoSync(force: true);
    expect(forced?.updatedCount, 1);
    expect(tasks.records.values.single.title, 'Updated Task');

    // Disabling auto-sync updates the scheduler and skips auto-sync.
    await actions.setAutoSyncEnabled(false);
    expect(scheduler.configureCalls.last, (enabled: false, hasCourses: true));
    api.courseworkItems = [
      const BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: '12',
        kind: BrightspaceItemKind.quiz,
        title: 'Skipped Quiz',
      ),
    ];
    expect(await actions.autoSync(force: true), isNull);
    expect(tasks.records, hasLength(1));

    // Re-enabling configures the scheduler; expiry flags reconnect quietly.
    await actions.setAutoSyncEnabled(true);
    expect(scheduler.configureCalls.last, (enabled: true, hasCourses: true));
    api.failure = const BrightspaceException(BrightspaceFailure.expired);
    expect(await actions.autoSync(force: true), isNull);
    expect((await repository.readAccount())!.needsReconnect, isTrue);
    expect(scheduler.cancelCount, 1);
    expect(container.read(brightspaceActionsProvider).hasError, isFalse);

    await actions.disconnect();
    expect(scheduler.cancelCount, 2);
  });

  test('Selecting or syncing Brightspace courses with no coursework creates subjects without duplicates', () async {
    final storage = MemoryBrightspaceStorage();
    final api = FakeBrightspaceApi();
    final repository = BrightspaceRepository(api: api, storage: storage);
    final tasks = MemoryTaskRepository();
    final organization = MemoryOrganizationRepository();
    final scheduler = FakeBrightspaceSyncScheduler();
    addTearDown(tasks.close);
    addTearDown(organization.close);
    final container = ProviderContainer(
      overrides: [
        brightspaceRepositoryProvider.overrideWithValue(repository),
        taskRepositoryProvider.overrideWithValue(tasks),
        organizationRepositoryProvider.overrideWithValue(organization),
        brightspaceSyncSchedulerProvider.overrideWithValue(scheduler),
        brightspaceBrowserSessionProvider.overrideWithValue(
          FakeBrightspaceBrowserSession(),
        ),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(api.close);

    await organization.create(OrganizationKind.subject, 'algorithms');

    final actions = container.read(brightspaceActionsProvider.notifier);
    await actions.finishLogin('https://school.example');
    await actions.setAutoSyncEnabled(false);

    // Course 101 and 102 have zero coursework items; both should still be
    // ensured as subjects immediately upon save without duplicating existing ones.
    expect(await actions.saveSelection({'101', '102'}), isTrue);
    var subjects = organization.catalog.ofKind(OrganizationKind.subject);
    expect(
      subjects.map((item) => item.name),
      unorderedEquals(['Software Engineering 2', 'algorithms']),
    );

    // Deselecting a course leaves existing subjects intact.
    expect(await actions.saveSelection({'102'}), isTrue);
    subjects = organization.catalog.ofKind(OrganizationKind.subject);
    expect(
      subjects.map((item) => item.name),
      unorderedEquals(['Software Engineering 2', 'algorithms']),
    );

    // Already-selected courses from an older version still get subjects on sync.
    await organization.delete(
      OrganizationKind.subject,
      subjects.firstWhere((item) => item.name == 'Software Engineering 2').id,
    );
    await repository.saveSelection({'101', '102'});
    final summary = await actions.syncCoursework();
    expect(summary, isNotNull);
    expect(
      organization.catalog
          .ofKind(OrganizationKind.subject)
          .map((item) => item.name),
      unorderedEquals(['Software Engineering 2', 'algorithms']),
    );
  });

  test('Enabling auto-sync, reconnecting, scheduler errors, and expiry alerts work reliably', () async {
    final storage = MemoryBrightspaceStorage();
    final api = FakeBrightspaceApi();
    final repository = BrightspaceRepository(api: api, storage: storage);
    final tasks = MemoryTaskRepository();
    final organization = MemoryOrganizationRepository();
    final preferences = MemoryPreferencesRepository();
    final reminders = FakeReminderScheduler();
    addTearDown(tasks.close);
    addTearDown(organization.close);
    addTearDown(preferences.close);
    addTearDown(api.close);

    final container = ProviderContainer(
      overrides: [
        brightspaceRepositoryProvider.overrideWithValue(repository),
        taskRepositoryProvider.overrideWithValue(tasks),
        organizationRepositoryProvider.overrideWithValue(organization),
        preferencesRepositoryProvider.overrideWithValue(preferences),
        reminderSchedulerProvider.overrideWithValue(reminders),
        brightspaceSyncSchedulerProvider.overrideWithValue(
          _ThrowingBrightspaceSyncScheduler(),
        ),
        brightspaceBrowserSessionProvider.overrideWithValue(
          FakeBrightspaceBrowserSession(),
        ),
      ],
    );
    addTearDown(container.dispose);

    final actions = container.read(brightspaceActionsProvider.notifier);
    // Even when WorkManager throws PlatformException, login + save + auto-sync succeed.
    expect(await actions.finishLogin('https://school.example'), isTrue);
    expect(await actions.setAutoSyncEnabled(false), isTrue);
    expect(await actions.saveSelection({'101'}), isTrue);

    api.courseworkItems = [
      const BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: '201',
        kind: BrightspaceItemKind.assignment,
        title: 'Synced On Toggle',
      ),
    ];

    // Toggling auto-sync ON must actually execute autoSync after _run finishes.
    expect(await actions.setAutoSyncEnabled(true), isTrue);
    await Future<void>.delayed(Duration.zero);
    await actions.autoSync();
    expect(tasks.records.values.map((t) => t.title), ['Synced On Toggle']);

    // Expiry during auto-sync triggers reconnect notification when enabled.
    api.failure = const BrightspaceException(BrightspaceFailure.expired);
    expect(await actions.autoSync(force: true), isNull);
    expect(reminders.reconnectNotificationsShown, 1);

    // Reconnecting clears reconnect notification and auto-syncs existing selection.
    api.failure = null;
    api.courseworkItems = [
      const BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: '201',
        kind: BrightspaceItemKind.assignment,
        title: 'Synced On Toggle',
      ),
      const BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: '202',
        kind: BrightspaceItemKind.quiz,
        title: 'Synced After Reconnect',
      ),
    ];
    expect(await actions.finishLogin('https://school.example'), isTrue);
    await Future<void>.delayed(Duration.zero);
    await actions.autoSync(force: true);
    expect(reminders.reconnectNotificationsCancelled, greaterThanOrEqualTo(2));
    expect(
      tasks.records.values.map((t) => t.title),
      containsAll(['Synced On Toggle', 'Synced After Reconnect']),
    );

    // Expiry does not notify when reconnectNotificationsEnabled is false.
    await preferences.save(
      AppPreferences.defaults.copyWith(reconnectNotificationsEnabled: false),
    );
    await Future<void>.delayed(Duration.zero);
    api.failure = const BrightspaceException(BrightspaceFailure.expired);
    expect(await actions.autoSync(force: true), isNull);
    expect(reminders.reconnectNotificationsShown, 1);
  });

  test('createAndSelectImportFolder validates blank names cleanly and reuses case-insensitive existing folders without Brightspace storage errors', () async {
    final storage = MemoryBrightspaceStorage();
    final api = FakeBrightspaceApi();
    final repository = BrightspaceRepository(api: api, storage: storage);
    final organization = MemoryOrganizationRepository();
    final tasks = MemoryTaskRepository(organization: organization);
    final scheduler = FakeBrightspaceSyncScheduler();
    addTearDown(api.close);
    addTearDown(tasks.close);
    addTearDown(organization.close);

    final container = ProviderContainer(
      overrides: [
        brightspaceRepositoryProvider.overrideWithValue(repository),
        taskRepositoryProvider.overrideWithValue(tasks),
        organizationRepositoryProvider.overrideWithValue(organization),
        brightspaceSyncSchedulerProvider.overrideWithValue(scheduler),
        brightspaceBrowserSessionProvider.overrideWithValue(
          FakeBrightspaceBrowserSession(),
        ),
      ],
    );
    addTearDown(container.dispose);

    final actions = container.read(brightspaceActionsProvider.notifier);
    await actions.finishLogin('https://school.example');
    final existingId = await organization.create(
      OrganizationKind.folder,
      'Homework',
    );

    // Blank name returns validation error and never mutates brightspaceActionsProvider to BrightspaceFailure.storage.
    final blankError = await actions.createAndSelectImportFolder(
      BrightspaceItemKind.assignment,
      '   ',
    );
    expect(blankError, 'Enter a folder name.');
    expect(container.read(brightspaceActionsProvider).hasError, isFalse);

    // Case-insensitive duplicate selects existing folder instead of failing.
    final duplicateError = await actions.createAndSelectImportFolder(
      BrightspaceItemKind.assignment,
      '  homework  ',
    );
    expect(duplicateError, isNull);
    final accountAfterDup = (await repository.readAccount())!;
    expect(
      accountAfterDup.importFolders.assignments,
      BrightspaceFolderDestination.folder(id: existingId, name: 'Homework'),
    );
    expect(organization.catalog.ofKind(OrganizationKind.folder), hasLength(1));

    // Brand-new name creates folder and selects it.
    final createError = await actions.createAndSelectImportFolder(
      BrightspaceItemKind.quiz,
      'Lab Quizzes',
    );
    expect(createError, isNull);
    final accountAfterCreate = (await repository.readAccount())!;
    expect(accountAfterCreate.importFolders.quizzes.folderName, 'Lab Quizzes');
    expect(
      organization.catalog.ofKind(OrganizationKind.folder).map((f) => f.name),
      containsAll(['Homework', 'Lab Quizzes']),
    );
  });

  test('Paused-worker concurrency with real OS mutex guards mid-flight folder changes, deletions, deselections, reconnect-vs-expiry, and Replace restores', () async {
    final tempDir = await Directory.systemTemp.createTemp('bs_sync_mutex_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final lockFile = File(p.join(tempDir.path, 'brightspace_sync.lock'));
    final mutex = OsFileTaskspaceMutex(
      lockFileProvider: () async => lockFile,
      pollInterval: const Duration(milliseconds: 10),
    );

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final organization = DriftOrganizationRepository(db);
    final tasks = DriftTaskRepository(db);
    final schedules = DriftScheduleRepository(db);
    final backupRepo = DriftBackupRepository(db);
    final storage = MemoryBrightspaceStorage();
    final api = _PausableBrightspaceApi();
    final repository = BrightspaceRepository(
      api: api,
      storage: storage,
      mutex: mutex,
    );
    final scheduler = FakeBrightspaceSyncScheduler();
    final reminders = FakeReminderScheduler();
    final widgets = FakeHomeWidgetUpdater();
    final prefs = MemoryPreferencesRepository();
    addTearDown(api.close);
    addTearDown(widgets.close);
    addTearDown(prefs.close);

    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        brightspaceMutexProvider.overrideWithValue(mutex),
        brightspaceRepositoryProvider.overrideWithValue(repository),
        taskRepositoryProvider.overrideWithValue(tasks),
        organizationRepositoryProvider.overrideWithValue(organization),
        scheduleRepositoryProvider.overrideWithValue(schedules),
        backupRepositoryProvider.overrideWithValue(backupRepo),
        brightspaceSyncSchedulerProvider.overrideWithValue(scheduler),
        brightspaceBrowserSessionProvider.overrideWithValue(
          FakeBrightspaceBrowserSession(),
        ),
        reminderSchedulerProvider.overrideWithValue(reminders),
        homeWidgetUpdaterProvider.overrideWithValue(widgets),
        preferencesRepositoryProvider.overrideWithValue(prefs),
      ],
    );
    addTearDown(container.dispose);

    await repository.connect('https://school.example', testCredentials);
    await repository.saveSelection({'101', '102'});
    final customFolderId = await organization.create(
      OrganizationKind.folder,
      'Custom',
    );
    api.courseworkItems = const [
      BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: 'a1',
        kind: BrightspaceItemKind.assignment,
        title: 'SE2 Essay',
      ),
      BrightspaceCourseworkItem(
        courseId: '102',
        courseName: 'Algorithms',
        itemId: 'a2',
        kind: BrightspaceItemKind.assignment,
        title: 'Algo Proof',
      ),
    ];

    // (a)+(c) Pause worker fetch, change import folder to Custom AND deselect
    // course 102 mid-flight -> only 101 is imported, routed into Custom.
    api.fetchStarted = Completer<void>();
    api.allowFetchFinish = Completer<void>();
    final sync1 = runBrightspaceCourseworkSync(
      brightspace: repository,
      tasks: tasks,
      reminders: reminders,
      organization: organization,
      syncScheduler: scheduler,
      requireAutoSyncEnabled: true,
    );
    await api.fetchStarted!.future;
    await repository.setImportFolders(
      BrightspaceImportFolders(
        mode: BrightspaceImportFolderMode.byKind,
        assignments: BrightspaceFolderDestination.folder(
          id: customFolderId,
          name: 'Custom',
        ),
        quizzes: const BrightspaceFolderDestination.autoDefault('Quizzes'),
        replaceEpoch: 0,
      ),
      replaceEpoch: 0,
    );
    await repository.saveSelection({'101'});
    api.allowFetchFinish!.complete();
    final outcome1 = await sync1;
    expect(outcome1.summary!.importedCount, 1);
    final allAfter1 = await tasks.watchTasks().first;
    expect(allAfter1.map((t) => t.title), ['SE2 Essay']);
    expect(allAfter1.single.folderId, customFolderId);

    // (b) Pause worker fetch, delete destination folder mid-flight -> new
    // item lands in Inbox and folder is NOT recreated.
    api.courseworkItems = const [
      BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: 'a3',
        kind: BrightspaceItemKind.assignment,
        title: 'After Folder Delete',
      ),
    ];
    api.fetchStarted = Completer<void>();
    api.allowFetchFinish = Completer<void>();
    final sync2 = runBrightspaceCourseworkSync(
      brightspace: repository,
      tasks: tasks,
      reminders: reminders,
      organization: organization,
      syncScheduler: scheduler,
      requireAutoSyncEnabled: true,
    );
    await api.fetchStarted!.future;
    await organization.delete(OrganizationKind.folder, customFolderId);
    api.allowFetchFinish!.complete();
    await sync2;
    final afterDeleteTask = (await tasks.watchTasks().first).singleWhere(
      (t) => t.title == 'After Folder Delete',
    );
    expect(afterDeleteTask.folderId, isNull);
    expect(
      (await organization.getCatalog()).ofKind(OrganizationKind.folder),
      isEmpty,
    );

    // (c2) Pause worker fetch, disable auto-sync mid-flight -> aborts cleanly.
    api.courseworkItems = const [
      BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: 'a4',
        kind: BrightspaceItemKind.assignment,
        title: 'Should Not Import When Disabled',
      ),
    ];
    api.fetchStarted = Completer<void>();
    api.allowFetchFinish = Completer<void>();
    final sync3 = runBrightspaceCourseworkSync(
      brightspace: repository,
      tasks: tasks,
      reminders: reminders,
      organization: organization,
      syncScheduler: scheduler,
      requireAutoSyncEnabled: true,
    );
    await api.fetchStarted!.future;
    await repository.setAutoSyncEnabled(false);
    api.allowFetchFinish!.complete();
    final outcome3 = await sync3;
    expect(outcome3.summary, isNull);
    expect(
      (await tasks.watchTasks().first).map((t) => t.title),
      isNot(contains('Should Not Import When Disabled')),
    );
    await repository.setAutoSyncEnabled(true);

    // (d) Pause worker fetch that will fail with expired, reconnect mid-flight
    // (generating a new connectionToken) -> stale worker MUST NOT cancel the
    // new session's periodic sync or emit a stale reconnect notification.
    final cancelsBefore = scheduler.cancelCount;
    final alertsBefore = reminders.reconnectNotificationsShown;
    api.fetchStarted = Completer<void>();
    api.allowFetchFinish = Completer<void>();
    final sync4 = runBrightspaceCourseworkSync(
      brightspace: repository,
      tasks: tasks,
      reminders: reminders,
      organization: organization,
      syncScheduler: scheduler,
      shouldNotifyReconnect: () async => true,
      requireAutoSyncEnabled: true,
    );
    await api.fetchStarted!.future;
    // Reconnect before stale worker sees expiry.
    final reconnected = await repository.connect(
      'https://school.example',
      testCredentials,
    );
    expect(reconnected.needsReconnect, isFalse);
    api.failure = const BrightspaceException(BrightspaceFailure.expired);
    api.allowFetchFinish!.complete();
    final outcome4 = await sync4;
    expect(outcome4.summary, isNull);
    expect(scheduler.cancelCount, cancelsBefore);
    expect(reminders.reconnectNotificationsShown, alertsBefore);
    expect((await repository.readAccount())!.needsReconnect, isFalse);
    api.failure = null;

    // (e) Bind folder ID 1, pause worker fetch, run a Replace restore whose
    // secure-storage reset fails -> worker reconciles with new DB epoch,
    // does NOT route into reused folder ID 1, and lands the new item in Inbox.
    final reusedFolderId = await organization.create(
      OrganizationKind.folder,
      'OldAssignments',
    );
    await repository.setImportFolders(
      BrightspaceImportFolders(
        mode: BrightspaceImportFolderMode.byKind,
        assignments: BrightspaceFolderDestination.folder(
          id: reusedFolderId,
          name: 'OldAssignments',
        ),
        quizzes: const BrightspaceFolderDestination.autoDefault('Quizzes'),
        replaceEpoch: 0,
      ),
      replaceEpoch: 0,
    );
    api.courseworkItems = const [
      BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: 'a5',
        kind: BrightspaceItemKind.assignment,
        title: 'After Replace Restore',
      ),
    ];
    api.fetchStarted = Completer<void>();
    api.allowFetchFinish = Completer<void>();
    final sync5 = runBrightspaceCourseworkSync(
      brightspace: repository,
      tasks: tasks,
      reminders: reminders,
      organization: organization,
      syncScheduler: scheduler,
      requireAutoSyncEnabled: true,
    );
    await api.fetchStarted!.future;
    storage.failWrites = true;
    await container
        .read(backupActionsProvider.notifier)
        .restoreBackup(
          PlannerBackup(
            exportedAt: DateTime(2026, 12, 2),
            subjects: const [],
            folders: [
              OrganizationItem(
                id: reusedFolderId,
                name: 'Unrelated Personal Folder',
                kind: OrganizationKind.folder,
              ),
            ],
            labels: const [],
            tasks: const [],
            schedules: const [],
          ),
          mode: BackupRestoreMode.replace,
        );
    storage.failWrites = false;
    api.allowFetchFinish!.complete();
    await sync5;
    final afterReplaceTask = (await tasks.watchTasks().first).singleWhere(
      (t) => t.title == 'After Replace Restore',
    );
    expect(afterReplaceTask.folderId, isNull);
  });

  test('Serialized OS reminders mutex prevents paused background sync from arming stale alarms after Settings disable, foreground mute, or deletion', () async {
    final tempDir = await Directory.systemTemp.createTemp('rem_sync_mutex_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final bsMutex = OsFileTaskspaceMutex(
      lockFileProvider: () async =>
          File(p.join(tempDir.path, 'brightspace_sync.lock')),
      pollInterval: const Duration(milliseconds: 10),
    );
    final remindersMutex = OsFileTaskspaceMutex(
      lockFileProvider: () async =>
          File(p.join(tempDir.path, 'reminders.lock')),
      pollInterval: const Duration(milliseconds: 10),
    );
    final prefsRepo = FilePreferencesRepository(
      directoryProvider: () async => tempDir,
    );
    addTearDown(prefsRepo.close);

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final organization = DriftOrganizationRepository(db);
    final tasks = DriftTaskRepository(db);
    final schedules = DriftScheduleRepository(db);
    final storage = MemoryBrightspaceStorage();
    final api = _PausableBrightspaceApi();
    final repository = BrightspaceRepository(
      api: api,
      storage: storage,
      mutex: bsMutex,
    );
    final reminders = FakeReminderScheduler();
    final scheduler = FakeBrightspaceSyncScheduler();
    addTearDown(api.close);

    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        taskRepositoryProvider.overrideWithValue(tasks),
        organizationRepositoryProvider.overrideWithValue(organization),
        scheduleRepositoryProvider.overrideWithValue(schedules),
        brightspaceRepositoryProvider.overrideWithValue(repository),
        brightspaceSyncSchedulerProvider.overrideWithValue(scheduler),
        reminderSchedulerProvider.overrideWithValue(reminders),
        preferencesRepositoryProvider.overrideWithValue(prefsRepo),
        brightspaceMutexProvider.overrideWithValue(bsMutex),
        remindersMutexProvider.overrideWithValue(remindersMutex),
      ],
    );
    addTearDown(container.dispose);

    await repository.connect('https://school.example', testCredentials);
    await repository.saveSelection({'101'});
    final futureDue = DateTime.now().add(const Duration(days: 4));

    // (a) Pause background worker mid-fetch while Settings disables task reminders.
    api.courseworkItems = [
      BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: 'rem-1',
        kind: BrightspaceItemKind.assignment,
        title: 'Disabled Mid-Fetch Task',
        dueAt: futureDue,
      ),
    ];
    api.fetchStarted = Completer<void>();
    api.allowFetchFinish = Completer<void>();
    final worker1 = runBrightspaceCourseworkSync(
      brightspace: repository,
      tasks: tasks,
      reminders: reminders,
      organization: organization,
      syncScheduler: scheduler,
      preferencesRepository: prefsRepo,
      remindersMutex: remindersMutex,
    );
    await api.fetchStarted!.future;
    await container
        .read(settingsActionsProvider.notifier)
        .setTaskRemindersEnabled(false);
    api.allowFetchFinish!.complete();
    await worker1;
    expect(reminders.activeTaskOffsets, isEmpty);

    // Re-enable task reminders -> startup/Settings resync schedules rem-1.
    await container
        .read(settingsActionsProvider.notifier)
        .setTaskRemindersEnabled(true);
    final task1 = (await tasks.listTasks()).single;
    expect(reminders.activeTaskOffsets[task1.id], defaultTaskReminderMinutes);

    // (b) Hold remindersMutex past retry intervals while worker wants to
    // schedule an updated deadline; inside the hold, foreground mutes task1
    // and deletes task2. Worker must wait and see fresh SQLite state.
    final task2Id = await tasks.createTask(
      TaskDraft(title: 'Temporary Task', dueAt: futureDue),
    );
    api.courseworkItems = [
      BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: 'rem-1',
        kind: BrightspaceItemKind.assignment,
        title: 'Disabled Mid-Fetch Task',
        dueAt: futureDue.add(const Duration(days: 1)),
      ),
    ];
    api.fetchStarted = Completer<void>();
    api.allowFetchFinish = Completer<void>();
    final worker2 = runBrightspaceCourseworkSync(
      brightspace: repository,
      tasks: tasks,
      reminders: reminders,
      organization: organization,
      syncScheduler: scheduler,
      preferencesRepository: prefsRepo,
      remindersMutex: remindersMutex,
    );
    await api.fetchStarted!.future;

    final holdAcquired = Completer<void>();
    final releaseHold = Completer<void>();
    final holder = remindersMutex.synchronized(() async {
      holdAcquired.complete();
      // Hold longer than multiple 10ms poll intervals to verify lifetime-bound exclusion.
      await Future<void>.delayed(const Duration(milliseconds: 55));
      await tasks.updateTask(
        task1.id,
        TaskDraft(
          title: task1.title,
          notes: task1.notes,
          dueAt: task1.dueAt,
          priority: task1.priority,
          subjectId: task1.subjectId,
          folderId: task1.folderId,
          labelIds: task1.labelIds,
          reminderMinutesBefore: reminderMutedSentinel,
        ),
      );
      await tasks.deleteTask(task2Id);
      await reminders.cancelTaskReminder(task1.id);
      await reminders.cancelTaskReminder(task2Id);
      await releaseHold.future;
    });
    await holdAcquired.future;
    api.allowFetchFinish!.complete();
    // Give worker time to finish SQLite commit and block on remindersMutex.
    await Future<void>.delayed(const Duration(milliseconds: 40));
    releaseHold.complete();
    await Future.wait([holder, worker2]);

    expect(reminders.activeTaskOffsets, isEmpty);
    expect(await tasks.getTask(task2Id), isNull);
    expect(
      (await tasks.getTask(task1.id))!.reminderMinutesBefore,
      reminderMutedSentinel,
    );
  });

  test('Cross-plan acceptance: paused sync preserves Inbox move and mute, routes new imports to updated folder, keeps Home/Tasks/Calendar parity, and reconciles alarms with permission granted or denied', () async {
    final tempDir = await Directory.systemTemp.createTemp('xplan_accept_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final bsMutex = OsFileTaskspaceMutex(
      lockFileProvider: () async =>
          File(p.join(tempDir.path, 'brightspace_sync.lock')),
      pollInterval: const Duration(milliseconds: 10),
    );
    final remindersMutex = OsFileTaskspaceMutex(
      lockFileProvider: () async =>
          File(p.join(tempDir.path, 'reminders.lock')),
      pollInterval: const Duration(milliseconds: 10),
    );
    final prefsRepo = FilePreferencesRepository(
      directoryProvider: () async => tempDir,
    );
    addTearDown(prefsRepo.close);

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final organization = DriftOrganizationRepository(db);
    final tasks = DriftTaskRepository(db);
    final schedules = DriftScheduleRepository(db);
    final storage = MemoryBrightspaceStorage();
    final api = _PausableBrightspaceApi();
    final repository = BrightspaceRepository(
      api: api,
      storage: storage,
      mutex: bsMutex,
    );
    final reminders = FakeReminderScheduler();
    final widgets = FakeHomeWidgetUpdater();
    final scheduler = FakeBrightspaceSyncScheduler();
    addTearDown(api.close);
    addTearDown(widgets.close);

    final now = DateTime.now();
    final todayAtNoon = DateTime(now.year, now.month, now.day, 12, 0);
    final initialDue = todayAtNoon.add(const Duration(days: 3));
    final shiftedDue = todayAtNoon.add(const Duration(days: 5));
    final newItemDue = todayAtNoon.add(const Duration(days: 4));

    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        taskRepositoryProvider.overrideWithValue(tasks),
        organizationRepositoryProvider.overrideWithValue(organization),
        scheduleRepositoryProvider.overrideWithValue(schedules),
        brightspaceRepositoryProvider.overrideWithValue(repository),
        brightspaceSyncSchedulerProvider.overrideWithValue(scheduler),
        reminderSchedulerProvider.overrideWithValue(reminders),
        homeWidgetUpdaterProvider.overrideWithValue(widgets),
        preferencesRepositoryProvider.overrideWithValue(prefsRepo),
        brightspaceMutexProvider.overrideWithValue(bsMutex),
        remindersMutexProvider.overrideWithValue(remindersMutex),
        homeClockProvider.overrideWithValue(() => todayAtNoon),
      ],
    );
    addTearDown(container.dispose);

    // Keep streams subscribed so derived Home/Tasks/Calendar providers update live.
    final tasksSub = container.listen(tasksProvider, (_, _) {});
    final schedulesSub = container.listen(schedulesProvider, (_, _) {});
    final homeSub = container.listen(homeOverviewProvider, (_, _) {});
    final plannerSub = container.listen(plannerSnapshotProvider, (_, _) {});
    addTearDown(tasksSub.close);
    addTearDown(schedulesSub.close);
    addTearDown(homeSub.close);
    addTearDown(plannerSub.close);

    // 1. Connect and import initial assignment (auto-creates Assignments folder, schedules default 1440m alarm).
    await repository.connect('https://school.example', testCredentials);
    await repository.saveSelection({'101'});
    api.courseworkItems = [
      BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: 'hw-1',
        kind: BrightspaceItemKind.assignment,
        title: 'Milestone 1',
        dueAt: initialDue,
      ),
    ];
    await runBrightspaceCourseworkSync(
      brightspace: repository,
      tasks: tasks,
      reminders: reminders,
      organization: organization,
      syncScheduler: scheduler,
      preferencesRepository: prefsRepo,
      remindersMutex: remindersMutex,
    );
    final initialTask = (await tasks.listTasks()).single;
    expect(initialTask.folderId, isNotNull);
    expect(
      reminders.activeTaskOffsets[initialTask.id],
      defaultTaskReminderMinutes,
    );

    // 2. Start a background sync with a shifted deadline for hw-1 AND a brand-new hw-2,
    // then pause the fetch mid-flight.
    api.courseworkItems = [
      BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: 'hw-1',
        kind: BrightspaceItemKind.assignment,
        title: 'Milestone 1 (Extended)',
        dueAt: shiftedDue,
      ),
      BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering 2',
        itemId: 'hw-2',
        kind: BrightspaceItemKind.assignment,
        title: 'Milestone 2',
        dueAt: newItemDue,
      ),
    ];
    api.fetchStarted = Completer<void>();
    api.allowFetchFinish = Completer<void>();
    final pausedSync = runBrightspaceCourseworkSync(
      brightspace: repository,
      tasks: tasks,
      reminders: reminders,
      organization: organization,
      syncScheduler: scheduler,
      preferencesRepository: prefsRepo,
      remindersMutex: remindersMutex,
    );
    await api.fetchStarted!.future;

    // 3. While background fetch is paused:
    // - Move hw-1 to Inbox (folderId: null) and mute its reminder (-1) via TaskActions.
    await container
        .read(taskActionsProvider.notifier)
        .updateTask(
          initialTask.id,
          TaskDraft(
            title: initialTask.title,
            notes: initialTask.notes,
            dueAt: initialTask.dueAt,
            priority: initialTask.priority,
            subjectId: initialTask.subjectId,
            folderId: null,
            labelIds: initialTask.labelIds,
            reminderMinutesBefore: reminderMutedSentinel,
          ),
        );
    // - Change Brightspace assignments destination to a new folder "Exam Prep".
    final folderErr = await container
        .read(brightspaceActionsProvider.notifier)
        .createAndSelectImportFolder(
          BrightspaceItemKind.assignment,
          'Exam Prep',
        );
    expect(folderErr, isNull);

    // 4. Resume background sync and wait for completion.
    api.allowFetchFinish!.complete();
    await pausedSync;
    await Future<void>.delayed(const Duration(milliseconds: 30));

    final allTasks = await tasks.listTasks();
    expect(allTasks, hasLength(2));
    final updatedHw1 = allTasks.singleWhere(
      (t) => t.brightspaceItemId == 'hw-1',
    );
    final importedHw2 = allTasks.singleWhere(
      (t) => t.brightspaceItemId == 'hw-2',
    );
    final examPrepFolder = (await organization.getCatalog())
        .ofKind(OrganizationKind.folder)
        .singleWhere((f) => f.name == 'Exam Prep');

    // Verify preserved Inbox placement + preserved mute + shifted deadline on hw-1.
    expect(updatedHw1.folderId, isNull);
    expect(updatedHw1.reminderMinutesBefore, reminderMutedSentinel);
    expect(updatedHw1.dueAt, shiftedDue);
    expect(updatedHw1.title, 'Milestone 1 (Extended)');

    // Verify updated destination + default alarm on hw-2; no alarm on muted hw-1.
    expect(importedHw2.folderId, examPrepFolder.id);
    expect(importedHw2.reminderMinutesBefore, isNull);
    expect(reminders.activeTaskOffsets, {
      importedHw2.id: defaultTaskReminderMinutes,
    });

    // Verify Home <-> Tasks count parity and Calendar markers on shiftedDue & newItemDue.
    final home = container.read(homeOverviewProvider).requireValue;
    final incompleteTasks = container
        .read(tasksProvider)
        .requireValue
        .where((t) => !t.isCompleted)
        .toList();
    final totalHomeIncomplete =
        home.overdueTasks.length + home.upcomingTasks.length;
    expect(totalHomeIncomplete, 2);
    expect(incompleteTasks.length, 2);
    expect(
      container
          .read(
            organizedTasksProvider((
              OrganizationKind.folder,
              examPrepFolder.id,
            )),
          )
          .requireValue
          .map((t) => t.id),
      [importedHw2.id],
    );

    final snapshot = container.read(plannerSnapshotProvider).requireValue;
    expect(snapshot.dayAgenda(shiftedDue).tasks.map((t) => t.id), [
      updatedHw1.id,
    ]);
    expect(snapshot.markersFor(shiftedDue).hasUpcomingIncompleteTask, isTrue);
    expect(snapshot.markersFor(newItemDue).hasUpcomingIncompleteTask, isTrue);
    expect(snapshot.markersFor(initialDue).hasIncompleteTask, isFalse);

    // Verify reconciliation with OS notification permission denied vs granted.
    reminders.notificationsEnabled = false;
    expect(await reminders.areNotificationsEnabled(), isFalse);
    await container
        .read(settingsActionsProvider.notifier)
        .setDefaultTaskReminderMinutes(60);
    expect(reminders.activeTaskOffsets, {importedHw2.id: 60});

    reminders.notificationsEnabled = true;
    expect(await reminders.areNotificationsEnabled(), isTrue);
    await container
        .read(settingsActionsProvider.notifier)
        .setDefaultTaskReminderMinutes(null);
    expect(reminders.activeTaskOffsets, {importedHw2.id: 0});
    expect(reminders.activeTaskDeadlineIds, isEmpty);

    await container
        .read(settingsActionsProvider.notifier)
        .setTaskRemindersEnabled(false);
    expect(reminders.activeTaskOffsets, isEmpty);
    expect(reminders.activeTaskDeadlineIds, isEmpty);
  });
}
