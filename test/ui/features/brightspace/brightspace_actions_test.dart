import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/data/repositories/brightspace_repository.dart';
import 'package:taskspace/data/services/brightspace_sync_scheduler.dart';
import 'package:taskspace/domain/models/app_preferences.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/ui/features/brightspace/view_models/brightspace_providers.dart';

import '../../../support/brightspace_fakes.dart';
import '../../../support/fake_reminder_scheduler.dart';
import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_preferences_repository.dart';
import '../../../support/memory_task_repository.dart';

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
}
