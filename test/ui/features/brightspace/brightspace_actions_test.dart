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
    addTearDown(tasks.close);
    final container = ProviderContainer(
      overrides: [
        brightspaceRepositoryProvider.overrideWithValue(repository),
        taskRepositoryProvider.overrideWithValue(tasks),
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
      addTearDown(tasks.close);
      final container = ProviderContainer(
        overrides: [
          brightspaceRepositoryProvider.overrideWithValue(repository),
          taskRepositoryProvider.overrideWithValue(tasks),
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
}
