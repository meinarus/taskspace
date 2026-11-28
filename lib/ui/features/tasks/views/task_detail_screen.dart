import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/reminder.dart';
import '../view_models/task_providers.dart';
import '../../organization/views/task_organization_summary.dart';
import 'task_format.dart';

class TaskDetailScreen extends ConsumerWidget {
  const TaskDetailScreen({required this.taskId, super.key});

  final int taskId;

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    PlannerTask task,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text(
          task.repeat == null ? 'This task will be permanently deleted.' : 'This task will be permanently deleted and will stop repeating.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete task'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final deleted = await ref
        .read(taskActionsProvider.notifier)
        .deleteTask(taskId);
    if (!context.mounted) return;
    if (deleted) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/tasks');
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not delete the task. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final taskState = ref.watch(taskProvider(taskId));
    final currentTask = taskState.asData?.value;
    final busy = ref.watch(taskActionsProvider).isLoading;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Task details'),
        actions: [
          if (currentTask != null) ...[
            IconButton(
              tooltip: 'Edit task',
              icon: const Icon(Icons.edit_outlined),
              onPressed: busy
                  ? null
                  : () => context.push('/tasks/$taskId/edit'),
            ),
            IconButton(
              tooltip: 'Delete task',
              icon: const Icon(Icons.delete_outline),
              onPressed: busy ? null : () => _delete(context, ref, currentTask),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: taskState.when(
          data: (task) {
            if (task == null) {
              return const Center(child: Text('Task not found.'));
            }
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    SelectableText(
                      task.title,
                      style: theme.textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 24),
                    Text('Deadline', style: theme.textTheme.labelLarge),
                    const SizedBox(height: 4),
                    Text(formatDeadline(context, task.dueAt)),
                    if (task.repeat case final repeat?) ...[
                      const SizedBox(height: 20),
                      Text('Repeat', style: theme.textTheme.labelLarge),
                      const SizedBox(height: 4),
                      Text(repeat.label),
                    ],
                    if (task.reminderMinutesBefore != null) ...[
                      const SizedBox(height: 20),
                      Text('Reminder', style: theme.textTheme.labelLarge),
                      const SizedBox(height: 4),
                      Text(formatReminderOffset(task.reminderMinutesBefore)),
                    ],
                    const SizedBox(height: 20),
                    Text('Priority', style: theme.textTheme.labelLarge),
                    const SizedBox(height: 4),
                    Text(task.priority.label),
                    if (task.isBrightspaceImported) ...[
                      const SizedBox(height: 20),
                      Text('Source', style: theme.textTheme.labelLarge),
                      const SizedBox(height: 4),
                      Text('Brightspace ${task.brightspaceItemKind!.label}'),
                    ],
                    const SizedBox(height: 24),
                    TaskOrganizationSummary(task: task),
                    const SizedBox(height: 24),
                    FilledButton.tonalIcon(
                      onPressed: busy
                          ? null
                          : () async {
                              final saved = await ref
                                  .read(taskActionsProvider.notifier)
                                  .setCompleted(task.id, !task.isCompleted);
                              if (!saved && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Could not update the task. Try again.',
                                    ),
                                  ),
                                );
                              }
                            },
                      icon: Icon(task.isCompleted ? Icons.undo : Icons.check),
                      label: Text(
                        task.isCompleted
                            ? 'Mark as pending'
                            : 'Mark as completed',
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 16),
                    Text('Notes', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    SelectableText(
                      task.notes.isEmpty ? 'No notes' : task.notes,
                    ),
                  ],
                ),
              ),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load the task.'),
                TextButton(
                  onPressed: () => ref.invalidate(taskProvider(taskId)),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
