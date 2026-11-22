import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/class_schedule.dart';
import '../../../../domain/models/reminder.dart';
import '../../home/view_models/home_overview_providers.dart';
import '../../schedule/view_models/schedule_providers.dart';
import '../../schedule/views/schedule_format.dart';
import '../../tasks/view_models/task_providers.dart';
import '../../tasks/views/task_list_tile.dart';
import '../view_models/planner_providers.dart';

class PlannerScreen extends ConsumerStatefulWidget {
  const PlannerScreen({super.key});

  @override
  ConsumerState<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends ConsumerState<PlannerScreen> {
  PlannerViewMode _viewMode = PlannerViewMode.day;
  late DateTime _selectedDate;
  late DateTime _visibleMonth;

  @override
  void initState() {
    super.initState();
    final now = ref.read(homeClockProvider)();
    _selectedDate = normalizeDate(now);
    _visibleMonth = DateTime(now.year, now.month);
  }

  void _selectDate(DateTime date) {
    final normalized = normalizeDate(date);
    setState(() {
      _selectedDate = normalized;
      _visibleMonth = DateTime(normalized.year, normalized.month);
    });
  }

  void _shiftMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
    });
  }

  void _shiftWeek(int deltaWeeks) {
    final nextDate = addCalendarDays(_selectedDate, deltaWeeks * 7);
    _selectDate(nextDate);
  }

  void _jumpToToday(DateTime today) {
    _selectDate(today);
  }

  void _openNewTaskForSelectedDate() {
    final initialDueAt = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      23,
      59,
    );
    context.push('/tasks/new', extra: initialDueAt);
  }

  @override
  Widget build(BuildContext context) {
    final snapshotAsync = ref.watch(plannerSnapshotProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Planner'),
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
            child: snapshotAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Could not load planner.'),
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
              data: (snapshot) {
                final today = snapshot.today;
                final showTodayButton = _viewMode == PlannerViewMode.day
                    ? _selectedDate != today ||
                          _visibleMonth.year != today.year ||
                          _visibleMonth.month != today.month
                    : startOfWeek(_selectedDate) != startOfWeek(today);

                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          SegmentedButton<PlannerViewMode>(
                            segments: const [
                              ButtonSegment<PlannerViewMode>(
                                value: PlannerViewMode.day,
                                icon: Icon(Icons.calendar_today_outlined),
                                label: Text('Day'),
                              ),
                              ButtonSegment<PlannerViewMode>(
                                value: PlannerViewMode.week,
                                icon: Icon(Icons.view_week_outlined),
                                label: Text('Week'),
                              ),
                            ],
                            selected: {_viewMode},
                            onSelectionChanged: (selection) =>
                                setState(() => _viewMode = selection.first),
                          ),
                          if (showTodayButton)
                            TextButton(
                              onPressed: () => _jumpToToday(today),
                              child: const Text('Today'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_viewMode == PlannerViewMode.day) ...[
                        _MonthCalendarCard(
                          visibleMonth: _visibleMonth,
                          selectedDate: _selectedDate,
                          snapshot: snapshot,
                          onPreviousMonth: () => _shiftMonth(-1),
                          onNextMonth: () => _shiftMonth(1),
                          onSelectDate: _selectDate,
                        ),
                        const SizedBox(height: 16),
                        _SelectedDayAgenda(
                          agenda: snapshot.dayAgenda(_selectedDate),
                          snapshot: snapshot,
                          theme: theme,
                        ),
                      ] else ...[
                        _WeekAgendaView(
                          weekStart: startOfWeek(_selectedDate),
                          snapshot: snapshot,
                          onPreviousWeek: () => _shiftWeek(-1),
                          onNextWeek: () => _shiftWeek(1),
                          onSelectDay: (date) {
                            _selectDate(date);
                            setState(() => _viewMode = PlannerViewMode.day);
                          },
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'planner-add-task-fab',
        onPressed: _openNewTaskForSelectedDate,
        icon: const Icon(Icons.add),
        label: const Text('Add task'),
      ),
    );
  }
}

class _MonthCalendarCard extends StatelessWidget {
  const _MonthCalendarCard({
    required this.visibleMonth,
    required this.selectedDate,
    required this.snapshot,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onSelectDate,
  });

  static const _weekdayHeaders = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  final DateTime visibleMonth;
  final DateTime selectedDate;
  final PlannerSnapshot snapshot;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final ValueChanged<DateTime> onSelectDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final days = monthCalendarDays(visibleMonth);
    final today = snapshot.today;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: onPreviousMonth,
                ),
                Expanded(
                  child: Text(
                    localizations.formatMonthYear(visibleMonth),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: onNextMonth,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                for (final label in _weekdayHeaders)
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          label,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            for (var weekStart = 0; weekStart < days.length; weekStart += 7)
              Row(
                children: [
                  for (var offset = 0; offset < 7; offset++)
                    Expanded(
                      child: _CalendarDayCell(
                        date: days[weekStart + offset],
                        inVisibleMonth:
                            days[weekStart + offset].month ==
                                visibleMonth.month &&
                            days[weekStart + offset].year == visibleMonth.year,
                        isSelected: days[weekStart + offset] == selectedDate,
                        isToday: days[weekStart + offset] == today,
                        markers: snapshot.markersFor(days[weekStart + offset]),
                        onTap: () => onSelectDate(days[weekStart + offset]),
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

class _CalendarDayCell extends StatelessWidget {
  const _CalendarDayCell({
    required this.date,
    required this.inVisibleMonth,
    required this.isSelected,
    required this.isToday,
    required this.markers,
    required this.onTap,
  });

  final DateTime date;
  final bool inVisibleMonth;
  final bool isSelected;
  final bool isToday;
  final PlannerDayMarkers markers;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasAnyTask = markers.hasIncompleteTask || markers.hasCompletedTask;

    final Color textColor;
    if (isSelected) {
      textColor = colors.onPrimary;
    } else if (!inVisibleMonth) {
      textColor = colors.onSurfaceVariant.withValues(alpha: 0.45);
    } else if (isToday) {
      textColor = colors.primary;
    } else {
      textColor = colors.onSurface;
    }

    final keyString =
        'planner-day-${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

    return Semantics(
      button: true,
      selected: isSelected,
      label: MaterialLocalizations.of(context).formatFullDate(date),
      child: InkWell(
        key: ValueKey(keyString),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected ? colors.primary : null,
                  border: !isSelected && isToday
                      ? Border.all(color: colors.primary, width: 1.5)
                      : null,
                ),
                child: Text(
                  '${date.day}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: textColor,
                    fontWeight: isSelected || isToday
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              SizedBox(
                height: 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (markers.hasClasses)
                      _MarkerDot(
                        color: isSelected ? colors.primary : colors.secondary,
                      ),
                    if (markers.hasClasses && hasAnyTask)
                      const SizedBox(width: 3),
                    if (hasAnyTask)
                      _MarkerDot(
                        color: markers.hasOverdueTask
                            ? colors.error
                            : markers.hasIncompleteTask
                            ? colors.primary
                            : colors.outline,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MarkerDot extends StatelessWidget {
  const _MarkerDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 5,
      height: 5,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }
}

class _SelectedDayAgenda extends StatelessWidget {
  const _SelectedDayAgenda({
    required this.agenda,
    required this.snapshot,
    required this.theme,
  });

  final PlannerDayAgenda agenda;
  final PlannerSnapshot snapshot;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final classCount = agenda.classes.length;
    final taskCount = agenda.tasks.length;
    final summary =
        '$classCount ${classCount == 1 ? 'class' : 'classes'} · '
        '$taskCount ${taskCount == 1 ? 'task' : 'tasks'}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                localizations.formatFullDate(agenda.date),
                style: theme.textTheme.titleLarge,
              ),
              if (agenda.isToday)
                Chip(
                  label: const Text('Today'),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            summary,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 16),
        _PlannerSubheader('Classes'),
        if (agenda.classes.isEmpty)
          const _PlannerEmptyLine('No classes scheduled for this date.')
        else
          for (var i = 0; i < agenda.classes.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _PlannerClassRow(
              entry: agenda.classes[i],
              isToday: agenda.isToday,
              nowMinutes: snapshot.nowMinutes,
            ),
          ],
        const SizedBox(height: 16),
        _PlannerSubheader('Tasks due'),
        if (agenda.tasks.isEmpty)
          const _PlannerEmptyLine('No tasks due on this date.')
        else
          for (var i = 0; i < agenda.tasks.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            TaskListTile(task: agenda.tasks[i], now: snapshot.now),
          ],
      ],
    );
  }
}

class _WeekAgendaView extends StatelessWidget {
  const _WeekAgendaView({
    required this.weekStart,
    required this.snapshot,
    required this.onPreviousWeek,
    required this.onNextWeek,
    required this.onSelectDay,
  });

  final DateTime weekStart;
  final PlannerSnapshot snapshot;
  final VoidCallback onPreviousWeek;
  final VoidCallback onNextWeek;
  final ValueChanged<DateTime> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final days = snapshot.weekAgenda(weekStart);
    final weekEnd = addCalendarDays(weekStart, 6);
    final startText = localizations.formatShortMonthDay(weekStart);
    final endText = localizations.formatShortMonthDay(weekEnd);
    final rangeLabel = weekStart.year == weekEnd.year
        ? '$startText – $endText, ${weekEnd.year}'
        : '$startText, ${weekStart.year} – $endText, ${weekEnd.year}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Previous week',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: onPreviousWeek,
                ),
                Expanded(
                  child: Text(
                    rangeLabel,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Next week',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: onNextWeek,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final day in days) ...[
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => onSelectDay(day.date),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    localizations.formatFullDate(day.date),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: day.isToday
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                  if (day.isToday)
                    Text(
                      'Today',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (day.isEmpty)
            const _PlannerEmptyLine('No classes or tasks.')
          else ...[
            for (var i = 0; i < day.classes.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              _PlannerClassRow(
                entry: day.classes[i],
                isToday: day.isToday,
                nowMinutes: snapshot.nowMinutes,
              ),
            ],
            if (day.classes.isNotEmpty && day.tasks.isNotEmpty)
              const Divider(height: 1),
            for (var i = 0; i < day.tasks.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              TaskListTile(task: day.tasks[i], now: snapshot.now),
            ],
          ],
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _PlannerSubheader extends StatelessWidget {
  const _PlannerSubheader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _PlannerEmptyLine extends StatelessWidget {
  const _PlannerEmptyLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Text(
        text,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _PlannerClassRow extends StatelessWidget {
  const _PlannerClassRow({
    required this.entry,
    required this.isToday,
    required this.nowMinutes,
  });

  final ClassScheduleEntry entry;
  final bool isToday;
  final int nowMinutes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inProgress =
        isToday &&
        entry.startMinutes <= nowMinutes &&
        nowMinutes < entry.endMinutes;
    final timeRange = formatScheduleTimeRange(
      context,
      entry.startMinutes,
      entry.endMinutes,
    );

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      leading: Icon(
        Icons.class_outlined,
        color: inProgress ? theme.colorScheme.primary : null,
      ),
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
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('/schedule/${entry.id}/edit'),
    );
  }
}
