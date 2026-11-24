import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/class_schedule.dart';
import '../../schedule/view_models/schedule_providers.dart';
import '../../schedule/views/schedule_format.dart';
import '../../tasks/view_models/task_providers.dart';
import '../../tasks/views/task_list_tile.dart';
import '../view_models/home_overview_providers.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(homeOverviewProvider);
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Home'),
        actions: [
          IconButton(
            tooltip: 'Backup and restore',
            icon: const Icon(Icons.backup_outlined),
            onPressed: () => context.push('/backup'),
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
            child: overview.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Could not load home overview.'),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () {
                        ref.invalidate(tasksProvider);
                        ref.invalidate(schedulesProvider);
                      },
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
              data: (data) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          localizations.formatFullDate(data.now),
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_countLabel(data.todayClasses.length, 'class', 'classes')} today · '
                          '${data.overdueTasks.length} overdue · '
                          '${data.upcomingTasks.length} upcoming',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _SectionHeader(
                    title: 'Overdue tasks',
                    color: data.overdueTasks.isNotEmpty
                        ? theme.colorScheme.error
                        : null,
                  ),
                  if (data.overdueTasks.isEmpty)
                    const _EmptySectionText('No overdue tasks.')
                  else
                    for (var i = 0; i < data.overdueTasks.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      TaskListTile(task: data.overdueTasks[i], now: data.now),
                    ],
                  const SizedBox(height: 20),
                  _SectionHeader(
                    title: 'Today’s classes',
                    trailing: TextButton(
                      onPressed: () => context.go('/schedule'),
                      child: const Text('View schedule'),
                    ),
                  ),
                  if (data.todayClasses.isEmpty)
                    const _EmptySectionText('No classes scheduled for today.')
                  else
                    for (var i = 0; i < data.todayClasses.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _TodayClassRow(
                        entry: data.todayClasses[i],
                        nowMinutes: data.nowMinutes,
                      ),
                    ],
                  const SizedBox(height: 20),
                  _SectionHeader(
                    title: 'Upcoming deadlines',
                    subtitle: 'Next 7 days',
                    trailing: TextButton(
                      onPressed: () => context.go('/tasks'),
                      child: const Text('All tasks'),
                    ),
                  ),
                  if (data.upcomingTasks.isEmpty)
                    const _EmptySectionText(
                      'No upcoming deadlines in the next 7 days.',
                    )
                  else
                    for (var i = 0; i < data.upcomingTasks.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      TaskListTile(task: data.upcomingTasks[i], now: data.now),
                    ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _countLabel(int count, String singular, String plural) =>
      '$count ${count == 1 ? singular : plural}';
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    this.subtitle,
    this.trailing,
    this.color,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 0, 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: color ?? theme.colorScheme.primary,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _EmptySectionText extends StatelessWidget {
  const _EmptySectionText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Text(
        text,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _TodayClassRow extends StatelessWidget {
  const _TodayClassRow({required this.entry, required this.nowMinutes});

  final ClassScheduleEntry entry;
  final int nowMinutes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inProgress =
        entry.startMinutes <= nowMinutes && nowMinutes < entry.endMinutes;
    final timeRange = formatScheduleTimeRange(
      context,
      entry.startMinutes,
      entry.endMinutes,
    );

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      title: Text(
        entry.subjectName,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(inProgress ? '$timeRange · In progress' : timeRange),
            if (entry.location.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(entry.location),
              ),
          ],
        ),
      ),
      trailing: Icon(
        Icons.chevron_right,
        color: inProgress ? theme.colorScheme.primary : null,
      ),
      onTap: () => context.push('/schedule/${entry.id}/edit'),
    );
  }
}
