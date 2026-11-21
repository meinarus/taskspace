import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/task_organization.dart';
import '../../organization/views/task_organization_badges.dart';
import '../view_models/task_providers.dart';
import 'task_format.dart';

class TaskListScreen extends ConsumerWidget {
  const TaskListScreen({this.group, super.key});

  final OrganizationItem? group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: Text(group?.name ?? 'Tasks'),
        actions: [
          IconButton(
            tooltip: 'Class schedule',
            icon: const Icon(Icons.calendar_view_week_outlined),
            onPressed: () => context.push('/schedule'),
          ),
          IconButton(
            tooltip: 'Brightspace',
            icon: const Icon(Icons.school_outlined),
            onPressed: () => context.push('/brightspace'),
          ),
          IconButton(
            tooltip: 'Organize tasks',
            icon: const Icon(Icons.folder_outlined),
            onPressed: () => context.push('/organization'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child:
                (group == null
                        ? ref.watch(tasksProvider)
                        : ref.watch(
                            organizedTasksProvider((group!.kind, group!.id)),
                          ))
                    .when(
                      data: (tasks) => tasks.isEmpty
                          ? const _EmptyTasks()
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                8,
                                16,
                                100,
                              ),
                              itemCount: tasks.length,
                              separatorBuilder: (context, index) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) =>
                                  _TaskRow(task: tasks[index]),
                            ),
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (error, stackTrace) => Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('Could not load tasks.'),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: () => ref.invalidate(tasksProvider),
                              child: const Text('Try again'),
                            ),
                          ],
                        ),
                      ),
                    ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/tasks/new', extra: group),
        icon: const Icon(Icons.add),
        label: const Text('New task'),
      ),
    );
  }
}

class _EmptyTasks extends StatelessWidget {
  const _EmptyTasks();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.checklist_rounded,
              size: 64,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 24),
            Text('No tasks yet', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            const Text(
              'Add a task to get started.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskRow extends ConsumerWidget {
  const _TaskRow({required this.task});

  final PlannerTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final overdue =
        !task.isCompleted &&
        task.dueAt != null &&
        task.dueAt!.isBefore(DateTime.now());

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
            if (task.isBrightspaceImported)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Brightspace · ${task.brightspaceItemKind!.label}'),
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
