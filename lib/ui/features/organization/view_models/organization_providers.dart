import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../domain/models/task_organization.dart';
import '../../tasks/view_models/task_providers.dart';

final organizationCatalogProvider =
    StreamProvider.autoDispose<OrganizationCatalog>((ref) {
      return ref.watch(organizationRepositoryProvider).watchCatalog();
    });

final organizationActionsProvider =
    NotifierProvider.autoDispose<OrganizationActions, AsyncValue<void>>(
      OrganizationActions.new,
    );

class OrganizationActions extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<bool> save(OrganizationKind kind, String name, {int? id}) =>
      _run(() async {
        final repository = ref.read(organizationRepositoryProvider);
        if (id == null) {
          await repository.create(kind, name);
        } else {
          await repository.rename(kind, id, name);
        }
      });

  Future<bool> delete(OrganizationItem item) => _run(
    () => ref.read(organizationRepositoryProvider).delete(item.kind, item.id),
  );

  Future<bool> _run(Future<void> Function() operation) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    try {
      await operation();
      if (ref.mounted) {
        ref.invalidate(taskProvider);
        state = const AsyncData(null);
      }
      return true;
    } catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return false;
    }
  }
}

String organizationError(Object? error) => error is OrganizationException
    ? error.message
    : 'Could not save changes. Try again.';
