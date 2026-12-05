import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/app_preferences.dart';
import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/reminder.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../../organization/views/task_organization_summary.dart';
import '../../settings/view_models/settings_providers.dart';
import '../view_models/task_providers.dart';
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
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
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

  String _formatReminderDetail(PlannerTask task, AppPreferences prefs) {
    if (!prefs.taskRemindersEnabled) {
      return 'Off (reminders paused in Settings)';
    }
    if (task.reminderMinutesBefore == reminderMutedSentinel) {
      return 'Off';
    }
    final isDefault = task.reminderMinutesBefore == null;
    final effectiveMinutes = resolveEffectiveTaskReminderMinutes(
      task.reminderMinutesBefore,
      prefs.defaultTaskReminderMinutes,
    )!;
    if (effectiveMinutes == 0) {
      return isDefault ? 'At deadline (default)' : 'At deadline only';
    }
    final now = DateTime.now();
    final dueAt = task.dueAt;
    if (!task.isCompleted &&
        dueAt != null &&
        dueAt.isAfter(now) &&
        !dueAt.subtract(Duration(minutes: effectiveMinutes)).isAfter(now)) {
      return 'At deadline';
    }
    final earlyLabel = formatReminderOffset(effectiveMinutes);
    return isDefault
        ? '$earlyLabel (default) · At deadline'
        : '$earlyLabel · At deadline';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final taskState = ref.watch(taskProvider(taskId));
    final currentTask = taskState.asData?.value;
    final busy = ref.watch(taskActionsProvider).isLoading;
    final prefs = ref.watch(appPreferencesProvider);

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
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  children: [
                    TaskspaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SelectableText(
                            task.title,
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              PriorityPill(
                                priority: task.priority,
                                compact: false,
                              ),
                              if (task.isBrightspaceImported)
                                StatusPill(
                                  label:
                                      'Brightspace · ${task.brightspaceItemKind!.label}',
                                  icon: Icons.school_outlined,
                                  backgroundColor: tokens.subtleSurface,
                                  foregroundColor:
                                      theme.colorScheme.onSurfaceVariant,
                                ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            onPressed: busy
                                ? null
                                : () async {
                                    final saved = await ref
                                        .read(taskActionsProvider.notifier)
                                        .setCompleted(
                                          task.id,
                                          !task.isCompleted,
                                        );
                                    if (!context.mounted) return;
                                    if (!saved) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Could not update the task. Try again.',
                                              ),
                                            ),
                                          );
                                    } else {
                                      HapticFeedback.lightImpact();
                                    }
                                  },
                            icon: Icon(
                              task.isCompleted ? Icons.undo : Icons.check,
                            ),
                            label: Text(
                              task.isCompleted
                                  ? 'Mark as pending'
                                  : 'Mark as completed',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    TaskspaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _DetailRow(
                            icon: Icons.calendar_today_outlined,
                            label: 'Deadline',
                            value: formatDeadline(context, task.dueAt),
                          ),
                          if (task.doAt != null) ...[
                            const SizedBox(height: 14),
                            _DetailRow(
                              icon: Icons.event_available_outlined,
                              label: 'Do date',
                              value: formatDoDate(context, task.doAt!),
                            ),
                          ],
                          if (task.repeat case final repeat?) ...[
                            const SizedBox(height: 14),
                            _DetailRow(
                              icon: Icons.repeat,
                              label: 'Repeat',
                              value: repeat.label,
                            ),
                          ],
                          if (task.dueAt != null) ...[
                            const SizedBox(height: 14),
                            _DetailRow(
                              icon:
                                  !prefs.taskRemindersEnabled ||
                                      task.reminderMinutesBefore ==
                                          reminderMutedSentinel
                                  ? Icons.notifications_off_outlined
                                  : Icons.notifications_none_outlined,
                              label: 'Reminder',
                              value: _formatReminderDetail(task, prefs),
                            ),
                          ],
                          const SizedBox(height: 14),
                          const Divider(),
                          const SizedBox(height: 14),
                          TaskOrganizationSummary(task: task),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    TaskspaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Notes', style: theme.textTheme.titleMedium),
                          const SizedBox(height: 8),
                          SelectableText(
                            task.notes.isEmpty ? 'No notes' : task.notes,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: task.notes.isEmpty
                                  ? theme.colorScheme.onSurfaceVariant
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: TaskspaceEmptyCard(
                icon: Icons.error_outline,
                title: 'Could not load the task',
                subtitle: 'Check your local planner data and try again.',
                action: OutlinedButton(
                  onPressed: () => ref.invalidate(taskProvider(taskId)),
                  child: const Text('Try again'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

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
              const SizedBox(height: 2),
              Text(value, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}
