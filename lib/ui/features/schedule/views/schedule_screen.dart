import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/tab_intents.dart';
import '../../../../domain/models/class_schedule.dart';
import '../../../../domain/models/task_organization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../../home/view_models/home_overview_providers.dart';
import '../../organization/view_models/organization_providers.dart';
import '../../planner/view_models/planner_providers.dart';
import '../../tasks/view_models/task_providers.dart';
import '../../tasks/views/task_list_tile.dart';
import '../../tasks/views/task_quick_add_sheet.dart';
import '../view_models/schedule_providers.dart';
import 'schedule_format.dart';

enum _CalendarLayout { month, week }

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  ScheduleTabMode _mode = ScheduleTabMode.calendar;
  _CalendarLayout _calendarLayout = _CalendarLayout.month;
  late DateTime _selectedDate;
  late DateTime _visibleMonth;
  int? _subjectFilterId;

  @override
  void initState() {
    super.initState();
    _selectedDate = normalizeDate(ref.read(homeClockProvider)());
    _visibleMonth = DateTime(_selectedDate.year, _selectedDate.month);
    Future.microtask(_consumeIntent);
  }

  void _consumeIntent() {
    if (!mounted) return;
    final intent = ref.read(scheduleTabIntentProvider);
    if (intent == null) return;
    ref.read(scheduleTabIntentProvider.notifier).clear();
    _applyIntent(intent);
  }

  void _applyIntent(ScheduleTabIntent intent) {
    setState(() {
      _mode = intent.mode;
      if (intent.focusDate != null) {
        _selectedDate = normalizeDate(intent.focusDate!);
        _visibleMonth = DateTime(_selectedDate.year, _selectedDate.month);
      }
    });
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

  void _shiftWeek(int delta) {
    _selectDate(addCalendarDays(_selectedDate, delta * 7));
  }

  void _setCalendarLayout(_CalendarLayout next, DateTime today) {
    if (_calendarLayout == next) return;
    setState(() {
      _calendarLayout = next;
      if (next == _CalendarLayout.week &&
          (_selectedDate.year != _visibleMonth.year ||
              _selectedDate.month != _visibleMonth.month)) {
        if (today.year == _visibleMonth.year &&
            today.month == _visibleMonth.month) {
          _selectedDate = today;
        } else {
          _selectedDate = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
        }
      } else if (next == _CalendarLayout.month) {
        _visibleMonth = DateTime(_selectedDate.year, _selectedDate.month);
      }
    });
  }

  void _openAddTask() {
    final initialDueAt = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      23,
      59,
    );
    showQuickAddTaskSheet(context, initialDueAt: initialDueAt);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(scheduleTabIntentProvider, (_, next) {
      if (next != null) {
        ref.read(scheduleTabIntentProvider.notifier).clear();
        _applyIntent(next);
      }
    });

    final snapshotAsync = ref.watch(plannerSnapshotProvider);
    final schedulesAsync = ref.watch(schedulesProvider);
    final catalog =
        ref.watch(organizationCatalogProvider).asData?.value ??
        const OrganizationCatalog();

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(title: const Text('Schedule')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: TaskspaceSegmentedControl<ScheduleTabMode>(
                    options: const [
                      SegmentOption(
                        value: ScheduleTabMode.calendar,
                        label: 'Calendar',
                        icon: Icons.calendar_month_outlined,
                      ),
                      SegmentOption(
                        value: ScheduleTabMode.classes,
                        label: 'Classes',
                        icon: Icons.menu_book_outlined,
                      ),
                    ],
                    selected: _mode,
                    onChanged: (next) => setState(() => _mode = next),
                  ),
                ),
                Expanded(
                  child: switch (_mode) {
                    ScheduleTabMode.calendar => snapshotAsync.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (_, _) => _ScheduleError(
                        onRetry: () {
                          ref.invalidate(tasksProvider);
                          ref.invalidate(schedulesProvider);
                        },
                      ),
                      data: (snapshot) => _CalendarAgendaView(
                        layout: _calendarLayout,
                        selectedDate: _selectedDate,
                        visibleMonth: _visibleMonth,
                        snapshot: snapshot,
                        onSelectDate: _selectDate,
                        onPrevious: () =>
                            _calendarLayout == _CalendarLayout.month
                            ? _shiftMonth(-1)
                            : _shiftWeek(-1),
                        onNext: () => _calendarLayout == _CalendarLayout.month
                            ? _shiftMonth(1)
                            : _shiftWeek(1),
                        onJumpToday: () => _selectDate(snapshot.today),
                        onChangeLayout: (next) =>
                            _setCalendarLayout(next, snapshot.today),
                      ),
                    ),
                    ScheduleTabMode.classes => schedulesAsync.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (_, _) => _ScheduleError(
                        onRetry: () => ref.invalidate(schedulesProvider),
                      ),
                      data: (entries) => _ClassesTimetableView(
                        entries: entries,
                        catalog: catalog,
                        selectedSubjectId: _subjectFilterId,
                        onSelectSubject: (id) =>
                            setState(() => _subjectFilterId = id),
                      ),
                    ),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: _mode == ScheduleTabMode.classes
          ? FloatingActionButton.extended(
              heroTag: 'schedule-add-class-fab',
              onPressed: () => context.push('/schedule/new'),
              icon: const Icon(Icons.add),
              label: const Text('Class'),
            )
          : FloatingActionButton.extended(
              heroTag: 'schedule-add-task-fab',
              onPressed: _openAddTask,
              icon: const Icon(Icons.add),
              label: const Text('Add task'),
            ),
    );
  }
}

class _ScheduleError extends StatelessWidget {
  const _ScheduleError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: TaskspaceEmptyCard(
          icon: Icons.error_outline,
          title: 'Could not load schedule',
          subtitle: 'Try refreshing your planner data.',
          action: OutlinedButton(
            onPressed: onRetry,
            child: const Text('Try again'),
          ),
        ),
      ),
    );
  }
}

class _CalendarAgendaView extends StatelessWidget {
  const _CalendarAgendaView({
    required this.layout,
    required this.selectedDate,
    required this.visibleMonth,
    required this.snapshot,
    required this.onSelectDate,
    required this.onPrevious,
    required this.onNext,
    required this.onJumpToday,
    required this.onChangeLayout,
  });

  final _CalendarLayout layout;
  final DateTime selectedDate;
  final DateTime visibleMonth;
  final PlannerSnapshot snapshot;
  final ValueChanged<DateTime> onSelectDate;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onJumpToday;
  final ValueChanged<_CalendarLayout> onChangeLayout;

  static const _dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final agenda = snapshot.dayAgenda(selectedDate);
    final totalEvents = agenda.classes.length + agenda.tasks.length;
    final isMonth = layout == _CalendarLayout.month;

    final weekStart = startOfWeek(selectedDate);
    final weekEnd = addCalendarDays(weekStart, 6);
    final headerLabel = isMonth
        ? localizations.formatMonthYear(visibleMonth)
        : (weekStart.year == weekEnd.year
              ? '${localizations.formatShortMonthDay(weekStart)} – ${localizations.formatShortMonthDay(weekEnd)}, ${weekEnd.year}'
              : '${localizations.formatShortMonthDay(weekStart)}, ${weekStart.year} – ${localizations.formatShortMonthDay(weekEnd)}, ${weekEnd.year}');

    final todayMonth = DateTime(snapshot.today.year, snapshot.today.month);
    final showTodayAction =
        selectedDate != snapshot.today ||
        (isMonth && visibleMonth != todayMonth);

    final selectedWeekday = Weekday.fromIso(selectedDate.weekday).shortLabel;
    final selectedDateHeading =
        '$selectedWeekday, ${localizations.formatShortMonthDay(selectedDate)}';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 104),
      children: [
        TaskspaceCard(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: isMonth ? 'Previous month' : 'Previous week',
                    onPressed: onPrevious,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      headerLabel,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: isMonth ? 'Next month' : 'Next week',
                    onPressed: onNext,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Wrap(
                      spacing: 6,
                      children: [
                        ChoiceChip(
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          label: const Text('Month'),
                          selected: isMonth,
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            onChangeLayout(_CalendarLayout.month);
                          },
                        ),
                        ChoiceChip(
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          label: const Text('Week'),
                          selected: !isMonth,
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            onChangeLayout(_CalendarLayout.week);
                          },
                        ),
                      ],
                    ),
                    if (showTodayAction)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: onJumpToday,
                        icon: const Icon(Icons.today_outlined, size: 16),
                        label: const Text('Today'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (isMonth)
                _MonthCalendarGrid(
                  visibleMonth: visibleMonth,
                  selectedDate: selectedDate,
                  snapshot: snapshot,
                  onSelectDate: onSelectDate,
                )
              else
                Row(
                  children: [
                    for (var i = 0; i < 7; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            final day = addCalendarDays(weekStart, i);
                            final markers = snapshot.markersFor(day);
                            return _WeekStripCell(
                              date: day,
                              letter: _dayLetters[i],
                              isSelected: day == selectedDate,
                              isToday: day == snapshot.today,
                              markers: markers,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                onSelectDate(day);
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(selectedDateHeading, style: theme.textTheme.titleMedium),
                  if (agenda.isToday)
                    StatusPill(
                      label: 'TODAY',
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                    ),
                ],
              ),
            ),
            Text(
              totalEvents == 0
                  ? 'Free'
                  : '$totalEvents ${totalEvents == 1 ? 'item' : 'items'}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (agenda.isEmpty)
          TaskspaceEmptyCard(
            icon: Icons.event_available_outlined,
            title: 'Nothing scheduled',
            subtitle: agenda.isToday
                ? 'No classes or tasks for today.'
                : 'No classes or tasks on ${localizations.formatShortMonthDay(selectedDate)}.',
          )
        else ...[
          for (final entry in agenda.classes) ...[
            _ClassAgendaCard(
              entry: entry,
              inProgress:
                  agenda.isToday &&
                  entry.startMinutes <= snapshot.nowMinutes &&
                  snapshot.nowMinutes < entry.endMinutes,
            ),
            const SizedBox(height: 10),
          ],
          for (final task in agenda.tasks) ...[
            TaskListTile(
              task: task,
              now: snapshot.now,
              dayRoleLabel: agenda.taskRoleOnDay(task)?.label,
            ),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

class _MonthCalendarGrid extends StatelessWidget {
  const _MonthCalendarGrid({
    required this.visibleMonth,
    required this.selectedDate,
    required this.snapshot,
    required this.onSelectDate,
  });

  final DateTime visibleMonth;
  final DateTime selectedDate;
  final PlannerSnapshot snapshot;
  final ValueChanged<DateTime> onSelectDate;

  static const _headers = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final days = monthCalendarDays(visibleMonth);

    return Column(
      children: [
        Row(
          children: [
            for (final header in _headers)
              Expanded(
                child: Center(
                  child: Text(
                    header,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 2,
            crossAxisSpacing: 4,
            mainAxisExtent: 38,
          ),
          itemCount: days.length,
          itemBuilder: (context, index) {
            final date = days[index];
            final inMonth =
                date.month == visibleMonth.month &&
                date.year == visibleMonth.year;
            final selected = date == selectedDate;
            final isToday = date == snapshot.today;
            final markers = snapshot.markersFor(date);

            return Semantics(
              button: true,
              selected: selected,
              label: _daySemanticsLabel(localizations, date, markers, isToday),
              child: ExcludeSemantics(
                child: Material(
                  color: selected
                      ? theme.colorScheme.primary
                      : (isToday
                            ? theme.colorScheme.primaryContainer
                            : Colors.transparent),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onSelectDate(date);
                    },
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 3,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '${date.day}',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: selected
                                    ? theme.colorScheme.onPrimary
                                    : inMonth
                                    ? theme.colorScheme.onSurface
                                    : theme.colorScheme.onSurfaceVariant
                                          .withValues(alpha: 0.42),
                                fontWeight: selected || isToday
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            _DayMarkersRow(
                              markers: markers,
                              selected: selected,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _DayMarkersRow extends StatelessWidget {
  const _DayMarkersRow({required this.markers, required this.selected});

  final PlannerDayMarkers markers;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = <Widget>[];

    if (markers.hasClasses) {
      items.add(
        Container(
          width: 4,
          height: 4,
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.onPrimary.withValues(alpha: 0.7)
                : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
            shape: BoxShape.circle,
          ),
        ),
      );
    }

    if (markers.hasUpcomingIncompleteTask) {
      items.add(
        Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.onPrimary
                : theme.colorScheme.primary,
            borderRadius: BorderRadius.circular(1.5),
          ),
        ),
      );
    }

    if (markers.hasOverdueTask) {
      items.add(
        Transform.rotate(
          angle: 0.785398, // 45 degrees diamond for non-color differentiation
          child: Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: selected
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.error,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
        ),
      );
    }

    if (items.isEmpty) {
      return const SizedBox(height: 6);
    }

    return SizedBox(
      height: 6,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            items[i],
          ],
        ],
      ),
    );
  }
}

String _daySemanticsLabel(
  MaterialLocalizations localizations,
  DateTime date,
  PlannerDayMarkers markers,
  bool isToday,
) {
  final parts = <String>[
    localizations.formatMediumDate(date),
    if (isToday) 'today',
    if (markers.classCount > 0)
      '${markers.classCount} ${markers.classCount == 1 ? 'class' : 'classes'}',
    if (markers.upcomingTaskCount > 0)
      '${markers.upcomingTaskCount} ${markers.upcomingTaskCount == 1 ? 'task' : 'tasks'}',
    if (markers.overdueTaskCount > 0) '${markers.overdueTaskCount} overdue',
  ];
  return parts.join(', ');
}

class _ClassAgendaCard extends StatelessWidget {
  const _ClassAgendaCard({required this.entry, required this.inProgress});

  final ClassScheduleEntry entry;
  final bool inProgress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final accent = tokens.subjectColor(entry.subjectId);
    final timeRange = formatScheduleTimeRange(
      context,
      entry.startMinutes,
      entry.endMinutes,
    );

    return TaskspaceCard(
      padding: EdgeInsets.zero,
      radius: 16,
      backgroundColor: inProgress ? tokens.activeHighlightBg : tokens.card,
      borderColor: inProgress
          ? tokens.activeHighlightBorder
          : tokens.cardBorder,
      onTap: () => context.push('/schedule/${entry.id}/edit'),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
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
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        if (inProgress)
                          StatusPill(
                            label: 'NOW',
                            backgroundColor: theme.colorScheme.primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                          )
                        else if (entry.reminderMinutesBefore != null)
                          StatusPill(
                            label: formatReminderChip(
                              entry.reminderMinutesBefore!,
                            ),
                            icon: Icons.notifications_none_outlined,
                            backgroundColor: tokens.subtleSurface,
                            foregroundColor: theme.colorScheme.onSurfaceVariant,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.subjectName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    if (entry.location.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.meeting_room_outlined,
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              entry.location,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekStripCell extends StatelessWidget {
  const _WeekStripCell({
    required this.date,
    required this.letter,
    required this.isSelected,
    required this.isToday,
    required this.markers,
    required this.onTap,
  });

  final DateTime date;
  final String letter;
  final bool isSelected;
  final bool isToday;
  final PlannerDayMarkers markers;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final localizations = MaterialLocalizations.of(context);
    final bg = isSelected
        ? theme.colorScheme.primary
        : (isToday ? theme.colorScheme.primaryContainer : tokens.subtleSurface);
    final fg = isSelected
        ? theme.colorScheme.onPrimary
        : (isToday ? theme.colorScheme.primary : theme.colorScheme.onSurface);

    return Semantics(
      button: true,
      selected: isSelected,
      label: _daySemanticsLabel(localizations, date, markers, isToday),
      child: ExcludeSemantics(
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      letter,
                      maxLines: 1,
                      softWrap: false,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isSelected
                            ? theme.colorScheme.onPrimary.withValues(
                                alpha: 0.85,
                              )
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${date.day}',
                      maxLines: 1,
                      softWrap: false,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  _DayMarkersRow(markers: markers, selected: isSelected),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClassesTimetableView extends StatelessWidget {
  const _ClassesTimetableView({
    required this.entries,
    required this.catalog,
    required this.selectedSubjectId,
    required this.onSelectSubject,
  });

  final List<ClassScheduleEntry> entries;
  final OrganizationCatalog catalog;
  final int? selectedSubjectId;
  final ValueChanged<int?> onSelectSubject;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);

    if (entries.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: TaskspaceEmptyCard(
            icon: Icons.menu_book_outlined,
            title: 'No classes scheduled yet',
            subtitle: 'Add your weekly classes to build your timetable.',
            action: FilledButton.icon(
              onPressed: () => context.push('/schedule/new'),
              icon: const Icon(Icons.add),
              label: const Text('Add class'),
            ),
          ),
        ),
      );
    }

    final activeSubjectIds = <int>{for (final e in entries) e.subjectId};
    final filterSubjects = catalog
        .ofKind(OrganizationKind.subject)
        .where((s) => activeSubjectIds.contains(s.id))
        .toList();
    final effectiveSubjectId =
        selectedSubjectId != null &&
            activeSubjectIds.contains(selectedSubjectId)
        ? selectedSubjectId
        : null;

    final filtered = effectiveSubjectId == null
        ? entries
        : entries.where((e) => e.subjectId == effectiveSubjectId).toList();

    final totalMinutes = filtered.fold<int>(
      0,
      (sum, entry) => sum + (entry.endMinutes - entry.startMinutes),
    );
    final subjectCount = filtered.map((e) => e.subjectId).toSet().length;

    final grouped = <Weekday, List<ClassScheduleEntry>>{};
    for (final entry in filtered) {
      (grouped[entry.day] ??= []).add(entry);
    }
    final activeDays = Weekday.values.where(grouped.containsKey).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 104),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text(
            '$subjectCount ${subjectCount == 1 ? 'subject' : 'subjects'} · '
            '${filtered.length} ${filtered.length == 1 ? 'class' : 'classes'}/wk · '
            '${formatHoursCompact(totalMinutes)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        if (filterSubjects.length > 1) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  showCheckmark: false,
                  label: const Text('All Subjects'),
                  selected: effectiveSubjectId == null,
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    onSelectSubject(null);
                  },
                ),
                for (final subject in filterSubjects) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    showCheckmark: false,
                    avatar: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: tokens.subjectColor(subject.id),
                        shape: BoxShape.circle,
                      ),
                    ),
                    label: Text(subject.name),
                    selected: effectiveSubjectId == subject.id,
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      onSelectSubject(subject.id);
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        for (final day in activeDays) ...[
          _TimetableDaySection(day: day, entries: grouped[day]!),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}

class _TimetableDaySection extends StatelessWidget {
  const _TimetableDaySection({required this.day, required this.entries});

  final Weekday day;
  final List<ClassScheduleEntry> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dayMinutes = entries.fold<int>(
      0,
      (sum, entry) => sum + (entry.endMinutes - entry.startMinutes),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: day.label,
          count: entries.length,
          trailing: Text(
            '${formatHoursCompact(dayMinutes)} total',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _ClassAgendaCard(entry: entries[i], inProgress: false),
        ],
      ],
    );
  }
}
