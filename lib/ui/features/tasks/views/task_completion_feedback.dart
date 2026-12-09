import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../view_models/task_providers.dart';

/// Toggles [task]'s completion state and presents the confirmation / Undo
/// snackbar using the enclosing [ScaffoldMessengerState] and [ProviderContainer]
/// captured before awaiting the write.
///
/// Capturing both references up front ensures the toast still appears and its
/// Undo button still works even when completing or reopening [task] immediately
/// removes the originating row from the widget tree.
Future<bool> toggleTaskCompletionWithFeedback(
  BuildContext context, {
  required PlannerTask task,
  bool? completed,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final nextState = completed ?? !task.isCompleted;

  final saved = await container
      .read(taskActionsProvider.notifier)
      .setCompleted(task.id, nextState);

  if (messenger == null || !messenger.mounted) {
    return saved;
  }

  if (!saved) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(content: Text('Could not update the task. Try again.')),
      );
    return false;
  }

  HapticFeedback.lightImpact();
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        persist: false,
        content: Text(
          nextState ? 'Completed "${task.title}"' : 'Reopened "${task.title}"',
        ),
        action: task.repeat == null
            ? SnackBarAction(
                label: 'Undo',
                onPressed: () {
                  unawaited(
                    _undoTaskCompletion(
                      container: container,
                      messenger: messenger,
                      taskId: task.id,
                      restoreCompleted: !nextState,
                    ),
                  );
                },
              )
            : null,
      ),
    );
  return true;
}

Future<void> _undoTaskCompletion({
  required ProviderContainer container,
  required ScaffoldMessengerState messenger,
  required int taskId,
  required bool restoreCompleted,
}) async {
  late final bool restored;
  try {
    restored = await container
        .read(taskActionsProvider.notifier)
        .setCompleted(taskId, restoreCompleted);
  } on StateError {
    // Container was disposed (e.g. app shutdown or test teardown).
    return;
  }
  if (restored) {
    HapticFeedback.lightImpact();
    return;
  }
  if (!messenger.mounted) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      const SnackBar(
        content: Text('Could not undo the task update. Try again.'),
      ),
    );
}
