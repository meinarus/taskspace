import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/task_organization.dart';
import '../view_models/task_providers.dart';
import 'task_list_tile.dart';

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
                                  TaskListTile(task: tasks[index]),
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
      child: SingleChildScrollView(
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
