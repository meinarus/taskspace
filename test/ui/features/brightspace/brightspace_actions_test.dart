import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/data/repositories/brightspace_repository.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';
import 'package:taskspace/ui/features/brightspace/view_models/brightspace_providers.dart';

import '../../../support/brightspace_fakes.dart';
import '../../../support/memory_task_repository.dart';

void main() {
  test('Login validates before saving, cancellation leaves the previous connection intact, and reconnect preserves choices', () async {
    final storage = MemoryBrightspaceStorage();
    final api = FakeBrightspaceApi();
    final repository = BrightspaceRepository(api: api, storage: storage);
    final tasks = MemoryTaskRepository();
    final scheduler = FakeBrightspaceSyncScheduler();
    addTearDown(tasks.close);
    final container = ProviderContainer(
      overrides: [
        brightspaceRepositoryProvider.overrideWithValue(repository),
        taskRepositoryProvider.overrideWithValue(tasks),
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
      final scheduler = FakeBrightspaceSyncScheduler();
      addTearDown(tasks.close);
      final container = ProviderContainer(
        overrides: [
          brightspaceRepositoryProvider.overrideWithValue(repository),
          taskRepositoryProvider.overrideWithValue(tasks),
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
    final scheduler = FakeBrightspaceSyncScheduler();
    addTearDown(tasks.close);
    final container = ProviderContainer(
      overrides: [
        brightspaceRepositoryProvider.overrideWithValue(repository),
        taskRepositoryProvider.overrideWithValue(tasks),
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

    // Subsequent auto-sync within 15 minutes is throttled unless forced.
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
    expect(container.read(brightspaceActionsProvider).hasError, isFalse);

    await actions.disconnect();
    expect(scheduler.cancelCount, 1);
  });
}
