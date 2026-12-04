import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/tab_intents.dart';
import '../../../../domain/models/class_schedule.dart';
import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/task_organization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../../organization/view_models/organization_providers.dart';
import '../../schedule/view_models/schedule_providers.dart';
import '../../schedule/views/schedule_format.dart';
import '../../tasks/view_models/task_providers.dart';
import '../../tasks/views/task_list_tile.dart';
import '../../tasks/views/task_quick_add_sheet.dart';
import '../view_models/home_overview_providers.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _toggleComplete(
    BuildContext context,
    WidgetRef ref,
    PlannerTask task,
  ) async {
    final nextState = !task.isCompleted;
    final saved = await ref
        .read(taskActionsProvider.notifier)
        .setCompleted(task.id, nextState);
    if (!context.mounted) return;
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update the task. Try again.')),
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
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(homeOverviewProvider);
    final catalog =
        ref.watch(organizationCatalogProvider).asData?.value ??
        const OrganizationCatalog();
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final localizations = MaterialLocalizations.of(context);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(title: const Text('Today')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: overview.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: TaskspaceEmptyCard(
                    icon: Icons.error_outline,
                    title: 'Could not load home overview',
                    subtitle: 'Check your local planner data and try again.',
                    action: OutlinedButton(
                      onPressed: () {
                        ref.invalidate(tasksProvider);
                        ref.invalidate(schedulesProvider);
                      },
                      child: const Text('Try again'),
                    ),
                  ),
                ),
              ),
              data: (data) {
                final dueTodayCount = data.todayDueTasks.length;
                final overdueCount = data.overdueTasks.length;
                final upcomingCount = data.futureUpcomingTasks.length;

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        localizations.formatFullDate(data.now),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TaskspaceCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _GlancePill(
                                label: '$dueTodayCount due today',
                                dotColor: theme.colorScheme.primary,
                                backgroundColor: tokens.subtleSurface,
                                foregroundColor: theme.colorScheme.onSurface,
                                onTap: () {
                                  ref
                                      .read(tasksFilterIntentProvider.notifier)
                                      .request(
                                        TasksQuickFilter.today,
                                        referenceNow: data.now,
                                      );
                                  context.go('/tasks');
                                },
                              ),
                              if (overdueCount > 0)
                                _GlancePill(
                                  label: '$overdueCount overdue',
                                  icon: Icons.warning_amber_rounded,
                                  backgroundColor: tokens.highPriorityBg,
                                  foregroundColor: tokens.highPriorityFg,
                                  onTap: () {
                                    ref
                                        .read(
                                          tasksFilterIntentProvider.notifier,
                                        )
                                        .request(
                                          TasksQuickFilter.overdue,
                                          referenceNow: data.now,
                                        );
                                    context.go('/tasks');
                                  },
                                ),
                              _GlancePill(
                                label: '$upcomingCount upcoming',
                                icon: Icons.schedule_rounded,
                                backgroundColor: tokens.subtleSurface,
                                foregroundColor:
                                    theme.colorScheme.onSurfaceVariant,
                                onTap: () {
                                  ref
                                      .read(tasksFilterIntentProvider.notifier)
                                      .request(
                                        TasksQuickFilter.upcoming,
                                        referenceNow: data.now,
                                      );
                                  context.go('/tasks');
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          ResponsiveActionRow(
                            first: FilledButton.icon(
                              onPressed: () => showQuickAddTaskSheet(context),
                              icon: const Icon(
                                Icons.add_task_rounded,
                                size: 18,
                              ),
                              label: const Text(
                                'Task',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            second: FilledButton.tonalIcon(
                              onPressed: () => context.push('/schedule/new'),
                              style: FilledButton.styleFrom(
                                backgroundColor: tokens.subtleSurface,
                                foregroundColor: theme.colorScheme.primary,
                              ),
                              icon: const Icon(
                                Icons.calendar_today_outlined,
                                size: 17,
                              ),
                              label: const Text(
                                'Class',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (data.overdueTasks.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      SectionHeading(
                        title: 'Overdue',
                        count: data.overdueTasks.length,
                        accentColor: theme.colorScheme.error,
                      ),
                      const SizedBox(height: 10),
                      TaskspaceCard(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          children: [
                            for (
                              var i = 0;
                              i < data.overdueTasks.length;
                              i++
                            ) ...[
                              if (i > 0)
                                const Divider(indent: 52, endIndent: 16),
                              TaskListTile(
                                task: data.overdueTasks[i],
                                now: data.now,
                                embedded: true,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    SectionHeading(
                      title: 'Today timeline',
                      count: data.todayTimeline.length,
                      trailing: TextButton(
                        onPressed: () {
                          ref
                              .read(scheduleTabIntentProvider.notifier)
                              .request(
                                ScheduleTabMode.calendar,
                                focusDate: data.now,
                              );
                          context.go('/schedule');
                        },
                        child: const Text('Calendar'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (data.todayTimeline.isEmpty)
                      TaskspaceCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 18,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.wb_sunny_outlined,
                              color: theme.colorScheme.onSurfaceVariant,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Nothing scheduled for today.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () {
                                ref
                                    .read(scheduleTabIntentProvider.notifier)
                                    .request(
                                      ScheduleTabMode.calendar,
                                      focusDate: data.now,
                                    );
                                context.go('/schedule');
                              },
                              child: const Text('View calendar'),
                            ),
                          ],
                        ),
                      )
                    else
                      RepaintBoundary(
                        child: TaskspaceCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Column(
                            children: [
                              for (
                                var i = 0;
                                i < data.todayTimeline.length;
                                i++
                              )
                                _TimelineRow(
                                  item: data.todayTimeline[i],
                                  catalog: catalog,
                                  now: data.now,
                                  nowMinutes: data.nowMinutes,
                                  isFirst: i == 0,
                                  isLast: i == data.todayTimeline.length - 1,
                                  onToggleTask: (task) =>
                                      _toggleComplete(context, ref, task),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _GlancePill extends StatelessWidget {
  const _GlancePill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onTap,
    this.icon,
    this.dotColor,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: backgroundColor,
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dotColor != null) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              if (icon != null) ...[
                Icon(icon, size: 14, color: foregroundColor),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: foregroundColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.item,
    required this.catalog,
    required this.now,
    required this.nowMinutes,
    required this.isFirst,
    required this.isLast,
    required this.onToggleTask,
  });

  final HomeTimelineItem item;
  final OrganizationCatalog catalog;
  final DateTime now;
  final int nowMinutes;
  final bool isFirst;
  final bool isLast;
  final ValueChanged<PlannerTask> onToggleTask;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final isClass = item.kind == HomeTimelineKind.classSession;
    final schedule = item.schedule;
    final task = item.task;
    final inProgress =
        isClass &&
        schedule != null &&
        schedule.startMinutes <= nowMinutes &&
        nowMinutes < schedule.endMinutes;

    final dotColor = isClass
        ? theme.colorScheme.primary
        : theme.colorScheme.outline;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 22,
            child: Column(
              children: [
                SizedBox(
                  height: 14,
                  child: isFirst
                      ? null
                      : VerticalDivider(width: 1, color: tokens.cardBorder),
                ),
                Container(
                  width: inProgress ? 10 : 8,
                  height: inProgress ? 10 : 8,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(
                  child: isLast
                      ? const SizedBox.shrink()
                      : VerticalDivider(width: 1, color: tokens.cardBorder),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
              child: isClass && schedule != null
                  ? _TimelineClassCard(entry: schedule, inProgress: inProgress)
                  : _TimelineTaskCard(
                      task: task!,
                      isDo: item.kind == HomeTimelineKind.taskDo,
                      catalog: catalog,
                      onToggle: () => onToggleTask(task),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineClassCard extends StatelessWidget {
  const _TimelineClassCard({required this.entry, required this.inProgress});

  final ClassScheduleEntry entry;
  final bool inProgress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final timeRange = formatScheduleTimeRange(
      context,
      entry.startMinutes,
      entry.endMinutes,
    );

    return Material(
      color: inProgress ? tokens.activeHighlightBg : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: inProgress
            ? BorderSide(color: tokens.activeHighlightBorder)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/schedule/${entry.id}/edit'),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: inProgress ? 10 : 4,
            vertical: inProgress ? 8 : 4,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      timeRange,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (inProgress)
                    StatusPill(
                      label: 'NOW',
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                entry.subjectName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
              if (entry.location.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  entry.location,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TimelineTaskCard extends StatelessWidget {
  const _TimelineTaskCard({
    required this.task,
    required this.isDo,
    required this.catalog,
    required this.onToggle,
  });

  final PlannerTask task;
  final bool isDo;
  final OrganizationCatalog catalog;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final localizations = MaterialLocalizations.of(context);
    final subjectName = catalog.nameOf(
      OrganizationKind.subject,
      task.subjectId,
    );
    final timeLabel = isDo
        ? 'Planned today'
        : localizations.formatTimeOfDay(TimeOfDay.fromDateTime(task.dueAt!));

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.push('/tasks/${task.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  timeLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                StatusPill(
                  label: isDo ? 'Do' : 'Due',
                  backgroundColor: isDo
                      ? tokens.mediumPriorityBg
                      : tokens.highPriorityBg,
                  foregroundColor: isDo
                      ? tokens.mediumPriorityFg
                      : tokens.highPriorityFg,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Checkbox(
                    value: task.isCompleted,
                    semanticLabel: 'Complete ${task.title}',
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onChanged: (_) => onToggle(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      if (subjectName != null)
                        Text(
                          subjectName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
