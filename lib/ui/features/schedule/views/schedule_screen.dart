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

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  ScheduleTabMode _mode = ScheduleTabMode.today;
  late DateTime _selectedDate;
  int? _subjectFilterId;
  final Map<DateTime, GlobalKey> _weekDayKeys = {};

  @override
  void initState() {
    super.initState();
    _selectedDate = normalizeDate(ref.read(homeClockProvider)());
    Future.microtask(_consumeIntent);
  }

  void _consumeIntent() {
    if (!mounted) return;
    final intent = ref.read(scheduleTabIntentProvider);
    if (intent == null) return;
    ref.read(scheduleTabIntentProvider.notifier).clear();
    setState(() => _mode = intent);
  }

  void _selectDate(DateTime date) {
    setState(() => _selectedDate = normalizeDate(date));
  }

  void _shiftDays(int delta) {
    _selectDate(addCalendarDays(_selectedDate, delta));
  }

  void _scrollToWeekDay(DateTime day) {
    _selectDate(day);
    final key = _weekDayKeys[normalizeDate(day)];
    final ctx = key?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignment: 0.08,
      );
    }
  }

  Future<void> _openMonthPicker(PlannerSnapshot snapshot) async {
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) =>
          _MonthCalendarSheet(initialDate: _selectedDate, snapshot: snapshot),
    );
    if (picked != null && mounted) {
      _selectDate(picked);
    }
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
        setState(() => _mode = next);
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
                        value: ScheduleTabMode.today,
                        label: 'Today',
                        icon: Icons.calendar_today_outlined,
                      ),
                      SegmentOption(
                        value: ScheduleTabMode.week,
                        label: 'Week',
                        icon: Icons.view_week_outlined,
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
                    ScheduleTabMode.today => snapshotAsync.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (_, _) => _ScheduleError(
                        onRetry: () {
                          ref.invalidate(tasksProvider);
                          ref.invalidate(schedulesProvider);
                        },
                      ),
                      data: (snapshot) => _TodayAgendaView(
                        selectedDate: _selectedDate,
                        snapshot: snapshot,
                        onPreviousDay: () => _shiftDays(-1),
                        onNextDay: () => _shiftDays(1),
                        onJumpToday: () => _selectDate(snapshot.today),
                        onOpenCalendar: () => _openMonthPicker(snapshot),
                      ),
                    ),
                    ScheduleTabMode.week => snapshotAsync.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (_, _) => _ScheduleError(
                        onRetry: () {
                          ref.invalidate(tasksProvider);
                          ref.invalidate(schedulesProvider);
                        },
                      ),
                      data: (snapshot) => _WeekView(
                        selectedDate: _selectedDate,
                        snapshot: snapshot,
                        dayKeys: _weekDayKeys,
                        onPreviousWeek: () => _shiftDays(-7),
                        onNextWeek: () => _shiftDays(7),
                        onJumpToday: () => _scrollToWeekDay(snapshot.today),
                        onTapStripDay: _scrollToWeekDay,
                        onOpenDay: (date) {
                          _selectDate(date);
                          setState(() => _mode = ScheduleTabMode.today);
                        },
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

class _TodayAgendaView extends StatelessWidget {
  const _TodayAgendaView({
    required this.selectedDate,
    required this.snapshot,
    required this.onPreviousDay,
    required this.onNextDay,
    required this.onJumpToday,
    required this.onOpenCalendar,
  });

  final DateTime selectedDate;
  final PlannerSnapshot snapshot;
  final VoidCallback onPreviousDay;
  final VoidCallback onNextDay;
  final VoidCallback onJumpToday;
  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final localizations = MaterialLocalizations.of(context);
    final agenda = snapshot.dayAgenda(selectedDate);
    final totalEvents = agenda.classes.length + agenda.tasks.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      children: [
        Material(
          color: tokens.subtleSurface,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Previous day',
                  onPressed: onPreviousDay,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: onOpenCalendar,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 16,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              localizations.formatMediumDate(selectedDate),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.keyboard_arrow_down,
                            size: 16,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next day',
                  onPressed: onNextDay,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        SectionHeading(
          title: 'Agenda',
          count: totalEvents,
          trailing: agenda.isToday
              ? null
              : TextButton(onPressed: onJumpToday, child: const Text('Today')),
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
            TaskListTile(task: task, now: snapshot.now),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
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

class _WeekView extends StatelessWidget {
  const _WeekView({
    required this.selectedDate,
    required this.snapshot,
    required this.dayKeys,
    required this.onPreviousWeek,
    required this.onNextWeek,
    required this.onJumpToday,
    required this.onTapStripDay,
    required this.onOpenDay,
  });

  final DateTime selectedDate;
  final PlannerSnapshot snapshot;
  final Map<DateTime, GlobalKey> dayKeys;
  final VoidCallback onPreviousWeek;
  final VoidCallback onNextWeek;
  final VoidCallback onJumpToday;
  final ValueChanged<DateTime> onTapStripDay;
  final ValueChanged<DateTime> onOpenDay;

  static const _dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final localizations = MaterialLocalizations.of(context);
    final weekStart = startOfWeek(selectedDate);
    final days = snapshot.weekAgenda(weekStart);
    final weekEnd = addCalendarDays(weekStart, 6);
    final startText = localizations.formatShortMonthDay(weekStart);
    final endText = localizations.formatShortMonthDay(weekEnd);
    final rangeLabel = weekStart.year == weekEnd.year
        ? '$startText – $endText, ${weekEnd.year}'
        : '$startText, ${weekStart.year} – $endText, ${weekEnd.year}';
    final isCurrentWeek = weekStart == startOfWeek(snapshot.today);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      children: [
        Material(
          color: tokens.subtleSurface,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Previous week',
                  onPressed: onPreviousWeek,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    rangeLabel,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Next week',
                  onPressed: onNextWeek,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
        ),
        if (!isCurrentWeek) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onJumpToday,
              icon: const Icon(Icons.today_outlined, size: 16),
              label: const Text('Today'),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            for (var i = 0; i < days.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: _WeekStripCell(
                  letter: _dayLetters[i],
                  dayNumber: days[i].date.day,
                  isSelected: days[i].date == selectedDate,
                  isToday: days[i].isToday,
                  hasActivity: !days[i].isEmpty,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onTapStripDay(days[i].date);
                  },
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        for (final day in days) ...[
          _WeekDayCard(
            key: dayKeys.putIfAbsent(day.date, GlobalKey.new),
            day: day,
            snapshot: snapshot,
            onOpenDay: () => onOpenDay(day.date),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _WeekStripCell extends StatelessWidget {
  const _WeekStripCell({
    required this.letter,
    required this.dayNumber,
    required this.isSelected,
    required this.isToday,
    required this.hasActivity,
    required this.onTap,
  });

  final String letter;
  final int dayNumber;
  final bool isSelected;
  final bool isToday;
  final bool hasActivity;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final bg = isSelected
        ? theme.colorScheme.primary
        : (isToday ? theme.colorScheme.primaryContainer : tokens.subtleSurface);
    final fg = isSelected
        ? theme.colorScheme.onPrimary
        : (isToday ? theme.colorScheme.primary : theme.colorScheme.onSurface);

    return Material(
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
                        ? theme.colorScheme.onPrimary.withValues(alpha: 0.85)
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$dayNumber',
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
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: hasActivity
                      ? (isSelected
                            ? theme.colorScheme.onPrimary
                            : theme.colorScheme.primary)
                      : Colors.transparent,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeekDayCard extends StatelessWidget {
  const _WeekDayCard({
    required this.day,
    required this.snapshot,
    required this.onOpenDay,
    super.key,
  });

  final PlannerDayAgenda day;
  final PlannerSnapshot snapshot;
  final VoidCallback onOpenDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final localizations = MaterialLocalizations.of(context);
    final total = day.classes.length + day.tasks.length;
    final weekdayName = Weekday.fromIso(day.date.weekday).label;
    final shortDate = localizations.formatShortMonthDay(day.date);

    return TaskspaceCard(
      padding: const EdgeInsets.all(14),
      borderColor: day.isToday
          ? theme.colorScheme.primary.withValues(alpha: 0.45)
          : tokens.cardBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onOpenDay,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '$weekdayName, $shortDate',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: day.isToday
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                        if (day.isToday)
                          StatusPill(
                            label: 'TODAY',
                            backgroundColor: theme.colorScheme.primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                          ),
                      ],
                    ),
                  ),
                  Text(
                    total == 0
                        ? 'Free'
                        : '$total ${total == 1 ? 'item' : 'items'}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!day.isEmpty) ...[
            const SizedBox(height: 10),
            for (var i = 0; i < day.classes.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _CompactWeekClassRow(entry: day.classes[i]),
            ],
            if (day.classes.isNotEmpty && day.tasks.isNotEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(),
              ),
            for (var i = 0; i < day.tasks.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              TaskListTile(
                task: day.tasks[i],
                now: snapshot.now,
                embedded: true,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _CompactWeekClassRow extends StatelessWidget {
  const _CompactWeekClassRow({required this.entry});

  final ClassScheduleEntry entry;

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

    return Material(
      color: tokens.subtleSurface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/schedule/${entry.id}/edit'),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(width: 4, color: accent),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.subjectName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        entry.location.isEmpty
                            ? timeRange
                            : '$timeRange · ${entry.location}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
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
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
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

class _MonthCalendarSheet extends StatefulWidget {
  const _MonthCalendarSheet({
    required this.initialDate,
    required this.snapshot,
  });

  final DateTime initialDate;
  final PlannerSnapshot snapshot;

  @override
  State<_MonthCalendarSheet> createState() => _MonthCalendarSheetState();
}

class _MonthCalendarSheetState extends State<_MonthCalendarSheet> {
  static const _headers = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  late DateTime _visibleMonth;

  @override
  void initState() {
    super.initState();
    _visibleMonth = DateTime(widget.initialDate.year, widget.initialDate.month);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final days = monthCalendarDays(_visibleMonth);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BottomSheetHeader(title: 'Jump to date'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Previous month',
                            icon: const Icon(Icons.chevron_left),
                            onPressed: () => setState(() {
                              _visibleMonth = DateTime(
                                _visibleMonth.year,
                                _visibleMonth.month - 1,
                              );
                            }),
                          ),
                          Expanded(
                            child: Text(
                              localizations.formatMonthYear(_visibleMonth),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Next month',
                            icon: const Icon(Icons.chevron_right),
                            onPressed: () => setState(() {
                              _visibleMonth = DateTime(
                                _visibleMonth.year,
                                _visibleMonth.month + 1,
                              );
                            }),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          for (final h in _headers)
                            Expanded(
                              child: Center(
                                child: Text(
                                  h,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 7,
                              mainAxisSpacing: 4,
                              crossAxisSpacing: 4,
                              childAspectRatio: 1.05,
                            ),
                        itemCount: days.length,
                        itemBuilder: (context, index) {
                          final date = days[index];
                          final inMonth =
                              date.month == _visibleMonth.month &&
                              date.year == _visibleMonth.year;
                          final selected = date == widget.initialDate;
                          final isToday = date == widget.snapshot.today;
                          final markers = widget.snapshot.markersFor(date);
                          final hasDot =
                              markers.hasClasses ||
                              markers.hasIncompleteTask ||
                              markers.hasOverdueTask;

                          return Material(
                            color: selected
                                ? theme.colorScheme.primary
                                : (isToday
                                      ? theme.colorScheme.primaryContainer
                                      : Colors.transparent),
                            borderRadius: BorderRadius.circular(10),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => Navigator.pop(context, date),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        '${date.day}',
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              color: selected
                                                  ? theme.colorScheme.onPrimary
                                                  : inMonth
                                                  ? theme.colorScheme.onSurface
                                                  : theme
                                                        .colorScheme
                                                        .onSurfaceVariant
                                                        .withValues(
                                                          alpha: 0.45,
                                                        ),
                                              fontWeight: selected || isToday
                                                  ? FontWeight.w700
                                                  : FontWeight.w400,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Container(
                                        width: 4,
                                        height: 4,
                                        decoration: BoxDecoration(
                                          color: hasDot
                                              ? (selected
                                                    ? theme
                                                          .colorScheme
                                                          .onPrimary
                                                    : theme.colorScheme.primary)
                                              : Colors.transparent,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
