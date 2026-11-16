import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../view_models/task_providers.dart';
import 'task_format.dart';

class TaskDetailScreen extends ConsumerWidget {
  const TaskDetailScreen({required this.taskId, super.key});

  final int taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Task details')),
      body: SafeArea(
        child: ref
            .watch(taskProvider(taskId))
            .when(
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
                        const SizedBox(height: 20),
                        Text('Priority', style: theme.textTheme.labelLarge),
                        const SizedBox(height: 4),
                        Text(task.priority.label),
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
