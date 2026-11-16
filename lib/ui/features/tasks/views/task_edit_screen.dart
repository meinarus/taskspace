import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../view_models/task_providers.dart';
import 'task_form_screen.dart';

class TaskEditScreen extends ConsumerWidget {
  const TaskEditScreen({required this.taskId, super.key});

  final int taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(taskProvider(taskId))
        .when(
          data: (task) => task == null
              ? Scaffold(
                  appBar: AppBar(title: const Text('Edit task')),
                  body: const Center(child: Text('Task not found.')),
                )
              : TaskFormScreen(task: task),
          loading: () => Scaffold(
            appBar: AppBar(title: const Text('Edit task')),
            body: const Center(child: CircularProgressIndicator()),
          ),
          error: (error, stackTrace) => Scaffold(
            appBar: AppBar(title: const Text('Edit task')),
            body: Center(
              child: TextButton(
                onPressed: () => ref.invalidate(taskProvider(taskId)),
                child: const Text('Could not load the task. Try again'),
              ),
            ),
          ),
        );
  }
}
