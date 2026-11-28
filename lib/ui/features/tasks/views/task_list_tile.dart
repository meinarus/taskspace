import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/reminder.dart';
import '../../organization/views/task_organization_badges.dart';
import '../view_models/task_providers.dart';
import 'task_format.dart';

class TaskListTile extends ConsumerWidget {
  const TaskListTile({required this.task, this.now, super.key});

  final PlannerTask task;
  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final overdue =
        !task.isCompleted &&
        task.dueAt != null &&
        task.dueAt!.isBefore(now ?? DateTime.now());

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      leading: Checkbox(
        value: task.isCompleted,
        semanticLabel: task.isCompleted
            ? 'Mark ${task.title} as pending'
            : 'Complete ${task.title}',
        onChanged: ref.watch(taskActionsProvider).isLoading
            ? null
            : (value) async {
                final saved = await ref
                    .read(taskActionsProvider.notifier)
                    .setCompleted(task.id, value!);
                if (!saved && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Could not update the task. Try again.'),
                    ),
                  );
                }
              },
      ),
      title: Text(
        task.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          decoration: task.isCompleted ? TextDecoration.lineThrough : null,
          color: task.isCompleted ? theme.colorScheme.onSurfaceVariant : null,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${overdue ? 'Overdue: ' : ''}${formatDeadline(context, task.dueAt)}',
              style: TextStyle(color: overdue ? theme.colorScheme.error : null),
            ),
            const SizedBox(height: 4),
            Text(
              task.isCompleted
                  ? 'Completed'
                  : '${task.priority.label} priority',
            ),
            if (task.repeat case final repeat?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Repeats ${repeat.label.toLowerCase()}'),
              ),
            if (task.isBrightspaceImported)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Brightspace · ${task.brightspaceItemKind!.label}'),
              ),
            if (!task.isCompleted && task.reminderMinutesBefore != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Reminder: ${formatReminderOffset(task.reminderMinutesBefore)}',
                ),
              ),
            TaskOrganizationBadges(task: task),
          ],
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('/tasks/${task.id}'),
    );
  }
}
