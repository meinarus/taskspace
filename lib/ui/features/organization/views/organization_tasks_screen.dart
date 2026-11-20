import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/task_organization.dart';
import '../../tasks/views/task_list_screen.dart';
import '../view_models/organization_providers.dart';

class OrganizationTasksScreen extends ConsumerWidget {
  const OrganizationTasksScreen({
    required this.kind,
    required this.groupId,
    super.key,
  });
  final OrganizationKind? kind;
  final int groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(organizationCatalogProvider);
    return catalog.when(
      data: (catalog) {
        final name = kind == null ? null : catalog.nameOf(kind!, groupId);
        if (name != null) {
          return TaskListScreen(
            group: OrganizationItem(id: groupId, name: name, kind: kind!),
          );
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Tasks')),
          body: const Center(child: Text('This group no longer exists.')),
        );
      },
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Tasks')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, stackTrace) => Scaffold(
        appBar: AppBar(title: const Text('Tasks')),
        body: Center(
          child: TextButton(
            onPressed: () => ref.invalidate(organizationCatalogProvider),
            child: const Text('Could not load this group. Try again'),
          ),
        ),
      ),
    );
  }
}
