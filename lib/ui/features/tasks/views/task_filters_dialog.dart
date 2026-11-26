import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/task_organization.dart';
import '../../organization/view_models/organization_providers.dart';

enum TaskStatusFilter { pending, completed }

typedef TaskFilters = ({
  int? subjectId,
  TaskPriority? priority,
  TaskStatusFilter? status,
});

const TaskFilters noTaskFilters = (
  subjectId: null,
  priority: null,
  status: null,
);

class TaskFiltersDialog extends ConsumerStatefulWidget {
  const TaskFiltersDialog({required this.initial, super.key});

  final TaskFilters initial;

  @override
  ConsumerState<TaskFiltersDialog> createState() => _TaskFiltersDialogState();
}

class _TaskFiltersDialogState extends ConsumerState<TaskFiltersDialog> {
  late int? _subjectId = widget.initial.subjectId;
  late TaskPriority? _priority = widget.initial.priority;
  late TaskStatusFilter? _status = widget.initial.status;

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(organizationCatalogProvider);
    final subjects =
        catalog.value?.ofKind(OrganizationKind.subject) ?? const [];
    final subjectId =
        catalog.hasValue && !subjects.any((item) => item.id == _subjectId)
        ? null
        : _subjectId;
    return AlertDialog(
      title: const Text('Filter tasks'),
      scrollable: true,
      content: SizedBox(
        width: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (catalog.hasValue)
              _FilterField<int>(
                label: 'Subject',
                value: subjectId,
                allLabel: 'All subjects',
                options: {
                  for (final subject in subjects) subject.id: subject.name,
                },
                onChanged: (value) => setState(() => _subjectId = value),
              )
            else if (catalog.hasError)
              TextButton(
                onPressed: () => ref.invalidate(organizationCatalogProvider),
                child: const Text('Could not load subjects. Try again'),
              )
            else
              const Text('Loading subjects…'),
            const SizedBox(height: 16),
            _FilterField<TaskPriority>(
              label: 'Priority',
              value: _priority,
              allLabel: 'All priorities',
              options: {
                for (final priority in TaskPriority.values)
                  priority: priority.label,
              },
              onChanged: (value) => setState(() => _priority = value),
            ),
            const SizedBox(height: 16),
            _FilterField<TaskStatusFilter>(
              label: 'Status',
              value: _status,
              allLabel: 'All statuses',
              options: const {
                TaskStatusFilter.pending: 'Pending',
                TaskStatusFilter.completed: 'Completed',
              },
              onChanged: (value) => setState(() => _status = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, noTaskFilters),
          child: const Text('Clear filters'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop<TaskFilters>(context, (
            subjectId: subjectId,
            priority: _priority,
            status: _status,
          )),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

class _FilterField<T extends Object> extends StatelessWidget {
  const _FilterField({
    required this.label,
    required this.value,
    required this.allLabel,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T? value;
  final String allLabel;
  final Map<T, String> options;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    key: ValueKey((label, value)),
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    initialValue: value,
    isExpanded: true,
    items: [
      DropdownMenuItem<T>(child: Text(allLabel)),
      for (final option in options.entries)
        DropdownMenuItem<T>(
          value: option.key,
          child: Text(option.value, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: onChanged,
  );
}
