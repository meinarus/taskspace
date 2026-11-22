import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/class_schedule.dart';
import '../../../../domain/models/reminder.dart';
import '../view_models/schedule_providers.dart';
import 'schedule_format.dart';

class ScheduleScreen extends ConsumerWidget {
  const ScheduleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Class schedule'),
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
            child: ref
                .watch(schedulesProvider)
                .when(
                  data: (entries) {
                    if (entries.isEmpty) {
                      return const _EmptySchedule();
                    }
                    final grouped = <Weekday, List<ClassScheduleEntry>>{};
                    for (final entry in entries) {
                      (grouped[entry.day] ??= []).add(entry);
                    }
                    final days = Weekday.values
                        .where(grouped.containsKey)
                        .toList();
                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                      itemCount: days.length,
                      itemBuilder: (context, index) {
                        final day = days[index];
                        final dayEntries = grouped[day]!;
                        return _DaySection(day: day, entries: dayEntries);
                      },
                    );
                  },
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stackTrace) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Could not load class schedule.'),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => ref.invalidate(schedulesProvider),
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
        onPressed: () => context.push('/schedule/new'),
        icon: const Icon(Icons.add),
        label: const Text('Add class'),
      ),
    );
  }
}

class _DaySection extends StatelessWidget {
  const _DaySection({required this.day, required this.entries});

  final Weekday day;
  final List<ClassScheduleEntry> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: Text(
              day.label,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _ScheduleRow(entry: entries[i]),
          ],
        ],
      ),
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({required this.entry});

  final ClassScheduleEntry entry;

  @override
  Widget build(BuildContext context) {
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
            Text(timeRange),
            if (entry.location.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(entry.location),
              ),
            if (entry.reminderMinutesBefore != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Reminder: ${formatReminderOffset(entry.reminderMinutesBefore, atZeroLabel: 'At class time')}',
                ),
              ),
          ],
        ),
      ),
      trailing: const Icon(Icons.edit_outlined),
      onTap: () => context.push('/schedule/${entry.id}/edit'),
    );
  }
}

class _EmptySchedule extends StatelessWidget {
  const _EmptySchedule();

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
              Icons.calendar_view_week_outlined,
              size: 64,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 24),
            Text(
              'No classes scheduled yet',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'Add your weekly classes with subjects, days, times, and locations.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
