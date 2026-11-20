import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/task_organization.dart';
import '../view_models/organization_providers.dart';

class TaskOrganizationBadges extends ConsumerWidget {
  const TaskOrganizationBadges({required this.task, super.key});
  final PlannerTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (task.subjectId == null &&
        task.folderId == null &&
        task.labelIds.isEmpty) {
      return const SizedBox.shrink();
    }
    final catalog = ref.watch(organizationCatalogProvider).asData?.value;
    if (catalog == null) return const SizedBox.shrink();
    final subject = catalog.nameOf(OrganizationKind.subject, task.subjectId);
    final folder = catalog.nameOf(OrganizationKind.folder, task.folderId);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          if (subject != null) Text('Subject: $subject'),
          if (folder != null) Text('Folder: $folder'),
          for (final label in catalog.ofKind(OrganizationKind.label))
            if (task.labelIds.contains(label.id)) Text('#${label.name}'),
        ],
      ),
    );
  }
}
