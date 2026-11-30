import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/task_organization.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../view_models/organization_providers.dart';

class TaskOrganizationSummary extends ConsumerWidget {
  const TaskOrganizationSummary({required this.task, super.key});
  final PlannerTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return ref
        .watch(organizationCatalogProvider)
        .when(
          data: (catalog) {
            final subject = catalog.nameOf(
              OrganizationKind.subject,
              task.subjectId,
            );
            final folder = catalog.nameOf(
              OrganizationKind.folder,
              task.folderId,
            );
            final labels = catalog
                .ofKind(OrganizationKind.label)
                .where((item) => task.labelIds.contains(item.id))
                .toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SummaryRow(
                  icon: Icons.book_outlined,
                  label: 'Subject',
                  child: subject == null
                      ? Text(
                          'No subject',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : SubjectChip(name: subject, subjectId: task.subjectId),
                ),
                const SizedBox(height: 14),
                _SummaryRow(
                  icon: Icons.folder_outlined,
                  label: 'Folder',
                  child: Text(
                    folder ?? 'No folder',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: folder == null
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _SummaryRow(
                  icon: Icons.sell_outlined,
                  label: 'Tags',
                  child: labels.isEmpty
                      ? Text(
                          'No tags',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final item in labels)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                label: Text(
                                  item.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                        ),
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
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.child,
  });

  final IconData icon;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              child,
            ],
          ),
        ),
      ],
    );
  }
}
