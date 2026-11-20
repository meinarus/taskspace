import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/data/repositories/brightspace_repository.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';
import 'package:taskspace/ui/features/brightspace/view_models/brightspace_providers.dart';

import '../../../support/brightspace_fakes.dart';

void main() {
  test('Login validates before saving, cancellation leaves the previous connection intact, and reconnect preserves choices', () async {
    final storage = MemoryBrightspaceStorage();
    final api = FakeBrightspaceApi();
    final repository = BrightspaceRepository(api: api, storage: storage);
    final container = ProviderContainer(
      overrides: [
        brightspaceRepositoryProvider.overrideWithValue(repository),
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
}
