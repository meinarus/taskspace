import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/task_organization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../view_models/organization_providers.dart';
import 'organization_screen.dart';

class TaskOrganizationFields extends ConsumerWidget {
  const TaskOrganizationFields({
    required this.subjectId,
    required this.folderId,
    required this.labelIds,
    required this.onSubjectChanged,
    required this.onFolderChanged,
    required this.onLabelChanged,
    required this.enabled,
    super.key,
  });

  final int? subjectId;
  final int? folderId;
  final Set<int> labelIds;
  final ValueChanged<int?> onSubjectChanged;
  final ValueChanged<int?> onFolderChanged;
  final void Function(int id, bool selected) onLabelChanged;
  final bool enabled;

  Widget _selector(
    BuildContext context,
    OrganizationCatalog catalog,
    OrganizationKind kind,
    int? selected,
    ValueChanged<int?> onChanged,
  ) {
    final tokens = TaskspaceColors.of(context);
    final items = catalog.ofKind(kind);
    final value = catalog.nameOf(kind, selected) == null ? null : selected;
    final title = kind == OrganizationKind.subject ? 'Subject' : 'Folder';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TaskspaceDropdownField<int>(
          fieldKey: ValueKey((kind, value)),
          value: value,
          decoration: InputDecoration(
            labelText: title,
            prefixIcon: Icon(
              kind == OrganizationKind.subject
                  ? Icons.book_outlined
                  : Icons.folder_outlined,
              size: 19,
            ),
          ),
          items: [
            DropdownMenuItem<int>(child: Text('No ${kind.singular}')),
            ...items.map(
              (item) => DropdownMenuItem(
                value: item.id,
                child: Row(
                  children: [
                    if (kind == OrganizationKind.subject) ...[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: tokens.subjectColor(item.id),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          onChanged: enabled ? onChanged : null,
        ),
        TextButton.icon(
          onPressed: enabled
              ? () => showOrganizationEditor(context, kind)
              : null,
          icon: const Icon(Icons.add, size: 18),
          label: Text('New ${kind.singular}'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(organizationCatalogProvider)
      .when(
        data: (catalog) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Organization',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            _selector(
              context,
              catalog,
              OrganizationKind.subject,
              subjectId,
              onSubjectChanged,
            ),
            const SizedBox(height: 16),
            _selector(
              context,
              catalog,
              OrganizationKind.folder,
              folderId,
              onFolderChanged,
            ),
            const SizedBox(height: 16),
            Text('Tags', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            if (catalog.ofKind(OrganizationKind.label).isEmpty)
              const Text('No tags yet.'),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final item in catalog.ofKind(OrganizationKind.label))
                  FilterChip(
                    label: Text(item.name, overflow: TextOverflow.ellipsis),
                    selected: labelIds.contains(item.id),
                    onSelected: enabled
                        ? (selected) => onLabelChanged(item.id, selected)
                        : null,
                  ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton.icon(
                  onPressed: enabled
                      ? () => showOrganizationEditor(
                          context,
                          OrganizationKind.label,
                        )
                      : null,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('New tag'),
                ),
                TextButton(
                  onPressed: enabled
                      ? () => context.push('/organization')
                      : null,
                  child: const Text('Manage organization'),
                ),
              ],
            ),
          ],
        ),
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: LinearProgressIndicator(),
        ),
        error: (error, stackTrace) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Could not load subjects, folders, and tags.'),
            TextButton(
              onPressed: () => ref.invalidate(organizationCatalogProvider),
              child: const Text('Try again'),
            ),
          ],
        ),
      );
}
