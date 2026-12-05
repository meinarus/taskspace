import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/reminder.dart';
import '../../../../domain/models/task_organization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../../organization/view_models/organization_providers.dart';
import '../view_models/task_providers.dart';
import 'task_format.dart';

class TaskListTile extends ConsumerWidget {
  const TaskListTile({
    required this.task,
    this.now,
    this.embedded = false,
    this.dayRoleLabel,
    super.key,
  });

  final PlannerTask task;
  final DateTime? now;
  final bool embedded;
  final String? dayRoleLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final referenceNow = now ?? DateTime.now();
    final overdue =
        !task.isCompleted &&
        task.dueAt != null &&
        task.dueAt!.isBefore(referenceNow);

    final catalog =
        ref.watch(organizationCatalogProvider).asData?.value ??
        const OrganizationCatalog();
    final subjectName = catalog.nameOf(
      OrganizationKind.subject,
      task.subjectId,
    );
    final tagNames = [
      for (final id in task.labelIds)
        ?catalog.nameOf(OrganizationKind.label, id),
    ];

    final busy = ref.watch(taskActionsProvider).isLoading;

    final content = InkWell(
      borderRadius: BorderRadius.circular(embedded ? 12 : 16),
      onTap: () => context.push('/tasks/${task.id}'),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: embedded ? 8 : 12,
          vertical: 12,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: task.isCompleted,
              visualDensity: VisualDensity.compact,
              semanticLabel: task.isCompleted
                  ? 'Mark ${task.title} as pending'
                  : 'Complete ${task.title}',
              onChanged: busy
                  ? null
                  : (value) async {
                      final nextState = value!;
                      final saved = await ref
                          .read(taskActionsProvider.notifier)
                          .setCompleted(task.id, nextState);
                      if (!context.mounted) return;
                      if (!saved) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Could not update the task. Try again.',
                            ),
                          ),
                        );
                        return;
                      }
                      HapticFeedback.lightImpact();
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            content: Text(
                              nextState
                                  ? 'Completed "${task.title}"'
                                  : 'Reopened "${task.title}"',
                            ),
                            action: task.repeat == null
                                ? SnackBarAction(
                                    label: 'Undo',
                                    onPressed: () {
                                      ref
                                          .read(taskActionsProvider.notifier)
                                          .setCompleted(task.id, !nextState);
                                    },
                                  )
                                : null,
                          ),
                        );
                    },
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          task.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            decoration: task.isCompleted
                                ? TextDecoration.lineThrough
                                : null,
                            color: task.isCompleted
                                ? theme.colorScheme.onSurfaceVariant
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      if (task.priority == TaskPriority.high) ...[
                        const SizedBox(width: 8),
                        PriorityPill(priority: task.priority),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 5,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (dayRoleLabel != null)
                        StatusPill(
                          label: dayRoleLabel!,
                          backgroundColor: dayRoleLabel == 'Planned'
                              ? tokens.mediumPriorityBg
                              : tokens.subtleSurface,
                          foregroundColor: dayRoleLabel == 'Planned'
                              ? tokens.mediumPriorityFg
                              : theme.colorScheme.primary,
                        ),
                      if (subjectName != null)
                        SubjectChip(
                          name: subjectName,
                          subjectId: task.subjectId,
                          strikethrough: task.isCompleted,
                        ),
                      if (task.dueAt != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              overdue
                                  ? Icons.schedule_rounded
                                  : Icons.calendar_today_outlined,
                              size: 13,
                              color: overdue
                                  ? theme.colorScheme.error
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                '${overdue ? 'Overdue · ' : ''}${formatDeadline(context, task.dueAt, now: referenceNow)}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: overdue
                                      ? theme.colorScheme.error
                                      : theme.colorScheme.onSurfaceVariant,
                                  fontWeight: overdue
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      if (task.doAt != null && !task.isCompleted)
                        StatusPill(
                          label: formatDoDate(
                            context,
                            task.doAt!,
                            now: referenceNow,
                          ),
                          backgroundColor: tokens.mediumPriorityBg,
                          foregroundColor: tokens.mediumPriorityFg,
                        ),
                      if (task.isBrightspaceImported)
                        Tooltip(
                          message:
                              'Brightspace · ${task.brightspaceItemKind!.label}',
                          child: Icon(
                            Icons.school_outlined,
                            size: 13,
                            color: theme.colorScheme.onSurfaceVariant,
                            semanticLabel:
                                'Brightspace · ${task.brightspaceItemKind!.label}',
                          ),
                        ),
                      if (task.repeat case final repeat?)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.repeat,
                              size: 13,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                repeat.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      if (!task.isCompleted &&
                          task.reminderMinutesBefore != null &&
                          task.reminderMinutesBefore! >= 0)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.notifications_none_outlined,
                              size: 13,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                formatReminderOffset(
                                  task.reminderMinutesBefore,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      for (final tag in tagNames.take(2))
                        Text(
                          '#$tag',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      if (tagNames.length > 2)
                        Text(
                          '+${tagNames.length - 2}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (embedded) return content;

    return TaskspaceCard(
      padding: EdgeInsets.zero,
      radius: 16,
      backgroundColor: task.isCompleted ? tokens.subtleSurface : tokens.card,
      child: content,
    );
  }
}
