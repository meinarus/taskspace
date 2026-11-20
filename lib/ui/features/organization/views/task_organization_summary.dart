import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/task_organization.dart';
import '../view_models/organization_providers.dart';

class TaskOrganizationSummary extends ConsumerWidget {
  const TaskOrganizationSummary({required this.task, super.key});
  final PlannerTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(organizationCatalogProvider)
      .when(
        data: (catalog) {
          final subject = catalog.nameOf(
            OrganizationKind.subject,
            task.subjectId,
          );
          final folder = catalog.nameOf(OrganizationKind.folder, task.folderId);
          final labels = catalog
              .ofKind(OrganizationKind.label)
              .where((item) => task.labelIds.contains(item.id));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Subject', style: Theme.of(context).textTheme.labelLarge),
              Text(subject ?? 'No subject'),
              const SizedBox(height: 16),
              Text('Folder', style: Theme.of(context).textTheme.labelLarge),
              Text(folder ?? 'No folder'),
              const SizedBox(height: 16),
              Text('Labels', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 4),
              if (labels.isEmpty) const Text('No labels'),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: labels
                    .map(
                      (item) => Chip(
                        label: Text(item.name, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
              ),
            ],
          );
        },
        loading: () => const LinearProgressIndicator(),
        error: (error, stackTrace) => TextButton(
          onPressed: () => ref.invalidate(organizationCatalogProvider),
          child: const Text('Could not load organization. Try again'),
        ),
      );
}
