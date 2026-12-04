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

enum _AgendaScope { day, week, monthTasks }

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  ScheduleTabMode _mode = ScheduleTabMode.calendar;
  _AgendaScope _scope = _AgendaScope.week;
  bool _calendarCollapsed = false;
  late DateTime _selectedDate;
  late DateTime _visibleMonth;
  int? _subjectFilterId;
  final _scrollController = ScrollController();
  final _agendaHeadingKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _selectedDate = normalizeDate(ref.read(homeClockProvider)());
    _visibleMonth = DateTime(_selectedDate.year, _selectedDate.month);
    Future.microtask(_consumeIntent);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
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
        _scope = _AgendaScope.week;
      }
    });
    if (intent.focusDate != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      });
    }
  }

  void _selectDateForDay(DateTime date, {bool scrollToAgenda = false}) {
    final normalized = normalizeDate(date);
    setState(() {
      _selectedDate = normalized;
      _visibleMonth = DateTime(normalized.year, normalized.month);
      _scope = _AgendaScope.day;
    });
    if (scrollToAgenda) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _agendaHeadingKey.currentContext;
        if (mounted && ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: 0.06,
          );
        }
      });
    }
  }

  void _shiftMonth(int delta, DateTime today) {
    final nextMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
    final nextSelected =
        today.year == nextMonth.year && today.month == nextMonth.month
        ? today
        : DateTime(nextMonth.year, nextMonth.month, 1);
    setState(() {
      _visibleMonth = nextMonth;
      _selectedDate = nextSelected;
    });
  }

  void _shiftWeek(int delta, {bool keepHeadingVisible = false}) {
    final nextSelected = addCalendarDays(_selectedDate, delta * 7);
    setState(() {
      _selectedDate = nextSelected;
      _visibleMonth = DateTime(nextSelected.year, nextSelected.month);
    });
    if (keepHeadingVisible &&
        _scrollController.hasClients &&
        _scrollController.offset > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _agendaHeadingKey.currentContext;
        if (mounted && ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
          );
        }
      });
    }
  }

  void _jumpToday(DateTime today) {
    setState(() {
      _selectedDate = today;
      _visibleMonth = DateTime(today.year, today.month);
    });
  }

  void _toggleCalendarCollapsed() {
    final nextCollapsed = !_calendarCollapsed;
    setState(() => _calendarCollapsed = nextCollapsed);
    if (nextCollapsed &&
        _scrollController.hasClients &&
        _scrollController.offset > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients) {
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  Future<void> _openScopeSheet(PlannerSnapshot snapshot) async {
    final localizations = MaterialLocalizations.of(context);
    final selectedWeekday = Weekday.fromIso(_selectedDate.weekday).shortLabel;
    final dayTitle =
        '$selectedWeekday, ${localizations.formatShortMonthDay(_selectedDate)}';
    final weekStart = startOfWeek(_selectedDate);
    final weekEnd = addCalendarDays(weekStart, 6);
    final weekTitle =
        '${localizations.formatShortMonthDay(weekStart)} – ${localizations.formatShortMonthDay(weekEnd)}';
    final monthTitle = localizations.formatMonthYear(_visibleMonth);

    final picked = await showModalBottomSheet<_AgendaScope>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _AgendaScopeSheet(
        current: _scope,
        daySubtitle: '$dayTitle · classes and tasks',
        weekSubtitle: '$weekTitle · classes and tasks',
        monthSubtitle: '$monthTitle · tasks and deadlines',
      ),
    );
    if (picked != null && mounted) {
      final wasScrolled =
          _scrollController.hasClients && _scrollController.offset > 0;
      setState(() => _scope = picked);
      if (wasScrolled) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = _agendaHeadingKey.currentContext;
          if (mounted && ctx != null) {
            Scrollable.ensureVisible(
              ctx,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
            );
          }
        });
      }
    }
  }

  void _openAddTask(DateTime today) {
    DateTime targetDate;
    switch (_scope) {
      case _AgendaScope.day:
        targetDate = _selectedDate;
      case _AgendaScope.week:
        final weekStart = startOfWeek(_selectedDate);
        targetDate = startOfWeek(today) == weekStart ? today : _selectedDate;
      case _AgendaScope.monthTasks:
        targetDate =
            today.year == _visibleMonth.year &&
                today.month == _visibleMonth.month
            ? today
            : DateTime(_visibleMonth.year, _visibleMonth.month, 1);
    }
    final initialDueAt = DateTime(
      targetDate.year,
      targetDate.month,
      targetDate.day,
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
    final today =
        snapshotAsync.asData?.value.today ??
        normalizeDate(ref.read(homeClockProvider)());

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
                      data: (snapshot) {
                        final effectiveCollapsed =
                            _calendarCollapsed &&
                            _scope != _AgendaScope.monthTasks;
                        return _CalendarAgendaView(
                          scrollController: _scrollController,
                          agendaHeadingKey: _agendaHeadingKey,
                          scope: _scope,
                          collapsed: effectiveCollapsed,
                          selectedDate: _selectedDate,
                          visibleMonth: _visibleMonth,
                          snapshot: snapshot,
                          onSelectDate: (date) => _selectDateForDay(date),
                          onDrillIntoDay: (date) =>
                              _selectDateForDay(date, scrollToAgenda: true),
                          onPrevious: () => effectiveCollapsed
                              ? _shiftWeek(-1)
                              : _shiftMonth(-1, snapshot.today),
                          onNext: () => effectiveCollapsed
                              ? _shiftWeek(1)
                              : _shiftMonth(1, snapshot.today),
                          onPreviousWeek: () =>
                              _shiftWeek(-1, keepHeadingVisible: true),
                          onNextWeek: () =>
                              _shiftWeek(1, keepHeadingVisible: true),
                          onJumpToday: () => _jumpToday(snapshot.today),
                          onToggleCollapsed: _toggleCalendarCollapsed,
                          onOpenScopePicker: () => _openScopeSheet(snapshot),
                        );
                      },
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
              onPressed: () => _openAddTask(today),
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

class _AgendaScopeSheet extends StatelessWidget {
  const _AgendaScopeSheet({
    required this.current,
    required this.daySubtitle,
    required this.weekSubtitle,
    required this.monthSubtitle,
  });

  final _AgendaScope current;
  final String daySubtitle;
  final String weekSubtitle;
  final String monthSubtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final options = [
      (
        scope: _AgendaScope.day,
        icon: Icons.today_outlined,
        title: 'Selected day',
        subtitle: daySubtitle,
      ),
      (
        scope: _AgendaScope.week,
        icon: Icons.view_week_outlined,
        title: 'Week',
        subtitle: weekSubtitle,
      ),
      (
        scope: _AgendaScope.monthTasks,
        icon: Icons.calendar_month_outlined,
        title: 'Month tasks',
        subtitle: monthSubtitle,
      ),
    ];

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BottomSheetHeader(title: 'Agenda view'),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final option in options)
                    ListTile(
                      leading: Icon(
                        option.icon,
                        color: current == option.scope
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      title: Text(option.title),
                      subtitle: Text(option.subtitle),
                      trailing: current == option.scope
                          ? Icon(Icons.check, color: theme.colorScheme.primary)
                          : null,
                      onTap: () => Navigator.pop(context, option.scope),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CalendarAgendaView extends StatelessWidget {
  const _CalendarAgendaView({
    required this.scrollController,
    required this.agendaHeadingKey,
    required this.scope,
    required this.collapsed,
    required this.selectedDate,
    required this.visibleMonth,
    required this.snapshot,
    required this.onSelectDate,
    required this.onDrillIntoDay,
    required this.onPrevious,
    required this.onNext,
    required this.onPreviousWeek,
    required this.onNextWeek,
    required this.onJumpToday,
    required this.onToggleCollapsed,
    required this.onOpenScopePicker,
  });

  final ScrollController scrollController;
  final GlobalKey agendaHeadingKey;
  final _AgendaScope scope;
  final bool collapsed;
  final DateTime selectedDate;
  final DateTime visibleMonth;
  final PlannerSnapshot snapshot;
  final ValueChanged<DateTime> onSelectDate;
  final ValueChanged<DateTime> onDrillIntoDay;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onPreviousWeek;
  final VoidCallback onNextWeek;
  final VoidCallback onJumpToday;
  final VoidCallback onToggleCollapsed;
  final VoidCallback onOpenScopePicker;

  static const _dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);

    final weekStart = startOfWeek(selectedDate);
    final weekEnd = addCalendarDays(weekStart, 6);
    final weekRangeLabel = weekStart.year == weekEnd.year
        ? '${localizations.formatShortMonthDay(weekStart)} – ${localizations.formatShortMonthDay(weekEnd)}, ${weekEnd.year}'
        : '${localizations.formatShortMonthDay(weekStart)}, ${weekStart.year} – ${localizations.formatShortMonthDay(weekEnd)}, ${weekEnd.year}';
    final calendarHeaderLabel = collapsed
        ? weekRangeLabel
        : localizations.formatMonthYear(visibleMonth);

    final todayMonth = DateTime(snapshot.today.year, snapshot.today.month);
    final isCurrentWeek = weekStart == startOfWeek(snapshot.today);
    final showTodayAction = switch (scope) {
      _AgendaScope.day =>
        selectedDate != snapshot.today ||
            (!collapsed && visibleMonth != todayMonth),
      _AgendaScope.week =>
        !isCurrentWeek || (!collapsed && visibleMonth != todayMonth),
      _AgendaScope.monthTasks => visibleMonth != todayMonth,
    };
    final canToggleCalendar = scope != _AgendaScope.monthTasks;
    final showWeekSteppers = scope == _AgendaScope.week && !collapsed;

    // Prepare agenda data and heading for the active scope.
    final dayAgenda = snapshot.dayAgenda(selectedDate);
    final weekAgendas = snapshot.weekAgenda(weekStart);
    final monthAgendas = snapshot.monthTaskAgendas(visibleMonth);

    final String scopeHeadingLabel;
    final int displayedItemCount;
    final bool showTodayPill;

    switch (scope) {
      case _AgendaScope.day:
        final weekday = Weekday.fromIso(selectedDate.weekday).shortLabel;
        scopeHeadingLabel =
            '$weekday, ${localizations.formatShortMonthDay(selectedDate)}';
        displayedItemCount = dayAgenda.classes.length + dayAgenda.tasks.length;
        showTodayPill = dayAgenda.isToday;
      case _AgendaScope.week:
        scopeHeadingLabel = isCurrentWeek
            ? 'This week'
            : '${localizations.formatShortMonthDay(weekStart)} – ${localizations.formatShortMonthDay(weekEnd)}';
        displayedItemCount = weekAgendas.fold<int>(
          0,
          (sum, day) => sum + day.classes.length + day.tasks.length,
        );
        showTodayPill = false;
      case _AgendaScope.monthTasks:
        scopeHeadingLabel =
            '${localizations.formatMonthYear(visibleMonth)} tasks';
        displayedItemCount = monthAgendas.fold<int>(
          0,
          (sum, day) => sum + day.tasks.length,
        );
        showTodayPill = false;
    }

    return ListView(
      key: const ValueKey('schedule-calendar-list'),
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 104),
      children: [
        TaskspaceCard(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: collapsed ? 'Previous week' : 'Previous month',
                    onPressed: onPrevious,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      calendarHeaderLabel,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: collapsed ? 'Next week' : 'Next month',
                    onPressed: onNext,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              if (showTodayAction)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: onJumpToday,
                      icon: const Icon(Icons.today_outlined, size: 16),
                      label: const Text('Today'),
                    ),
                  ),
                ),
              if (!collapsed)
                _MonthCalendarGrid(
                  visibleMonth: visibleMonth,
                  selectedDate: selectedDate,
                  scope: scope,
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
                              isSelected:
                                  scope == _AgendaScope.day &&
                                  day == selectedDate,
                              isWeekHighlighted: scope == _AgendaScope.week,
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
              if (canToggleCalendar) ...[
                const SizedBox(height: 2),
                Center(
                  child: TextButton(
                    key: const ValueKey('schedule-calendar-collapse'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: theme.colorScheme.onSurfaceVariant,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      onToggleCollapsed();
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          collapsed
                              ? Icons.keyboard_arrow_down_rounded
                              : Icons.keyboard_arrow_up_rounded,
                          size: 18,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            collapsed ? 'Show month grid' : 'Show week strip',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          key: agendaHeadingKey,
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final compactHeading =
                constraints.maxWidth < 310 || textScale > 1.35;

            final scopeButton = Semantics(
              button: true,
              label: 'Change agenda view, currently $scopeHeadingLabel',
              child: InkWell(
                key: const ValueKey('schedule-agenda-scope-button'),
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  HapticFeedback.selectionClick();
                  onOpenScopePicker();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              scopeHeadingLabel,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.arrow_drop_down_rounded,
                            size: 22,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                      if (showTodayPill)
                        StatusPill(
                          label: 'TODAY',
                          backgroundColor: theme.colorScheme.primary,
                          foregroundColor: theme.colorScheme.onPrimary,
                        ),
                    ],
                  ),
                ),
              ),
            );

            final weekSteppers = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Previous week',
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    onPreviousWeek();
                  },
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Next week',
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    onNextWeek();
                  },
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            );

            final itemCountText = Text(
              displayedItemCount == 0
                  ? 'Free'
                  : '$displayedItemCount ${displayedItemCount == 1 ? 'item' : 'items'}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            );

            if (!showWeekSteppers) {
              return Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [scopeButton, itemCountText],
              );
            }

            if (compactHeading) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(alignment: Alignment.centerLeft, child: scopeButton),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [weekSteppers, itemCountText],
                  ),
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [scopeButton, weekSteppers],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                itemCountText,
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        switch (scope) {
          _AgendaScope.day => _DayAgendaBody(
            agenda: dayAgenda,
            snapshot: snapshot,
            selectedDate: selectedDate,
          ),
          _AgendaScope.week => _WeekAgendaBody(
            days: weekAgendas,
            snapshot: snapshot,
            onTapDay: onDrillIntoDay,
          ),
          _AgendaScope.monthTasks => _MonthTasksAgendaBody(
            month: visibleMonth,
            days: monthAgendas,
            snapshot: snapshot,
            onTapDay: onDrillIntoDay,
          ),
        },
      ],
    );
  }
}

class _DayAgendaBody extends StatelessWidget {
  const _DayAgendaBody({
    required this.agenda,
    required this.snapshot,
    required this.selectedDate,
  });

  final PlannerDayAgenda agenda;
  final PlannerSnapshot snapshot;
  final DateTime selectedDate;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    if (agenda.isEmpty) {
      return TaskspaceEmptyCard(
        icon: Icons.event_available_outlined,
        title: 'Nothing scheduled',
        subtitle: agenda.isToday
            ? 'No classes or tasks for today.'
            : 'No classes or tasks on ${localizations.formatShortMonthDay(selectedDate)}.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
    );
  }
}

class _WeekAgendaBody extends StatelessWidget {
  const _WeekAgendaBody({
    required this.days,
    required this.snapshot,
    required this.onTapDay,
  });

  final List<PlannerDayAgenda> days;
  final PlannerSnapshot snapshot;
  final ValueChanged<DateTime> onTapDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final localizations = MaterialLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in days) ...[
          _AgendaDayGroupCard(
            day: day,
            snapshot: snapshot,
            theme: theme,
            tokens: tokens,
            localizations: localizations,
            showClasses: true,
            onTapHeader: () => onTapDay(day.date),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _MonthTasksAgendaBody extends StatelessWidget {
  const _MonthTasksAgendaBody({
    required this.month,
    required this.days,
    required this.snapshot,
    required this.onTapDay,
  });

  final DateTime month;
  final List<PlannerDayAgenda> days;
  final PlannerSnapshot snapshot;
  final ValueChanged<DateTime> onTapDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final localizations = MaterialLocalizations.of(context);

    if (days.isEmpty) {
      return TaskspaceEmptyCard(
        icon: Icons.event_available_outlined,
        title: 'No tasks in ${localizations.formatMonthYear(month)}',
        subtitle:
            'Tap any date above to view classes or add a task for that day.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in days) ...[
          _AgendaDayGroupCard(
            day: day,
            snapshot: snapshot,
            theme: theme,
            tokens: tokens,
            localizations: localizations,
            showClasses: false,
            onTapHeader: () => onTapDay(day.date),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _AgendaDayGroupCard extends StatelessWidget {
  const _AgendaDayGroupCard({
    required this.day,
    required this.snapshot,
    required this.theme,
    required this.tokens,
    required this.localizations,
    required this.showClasses,
    required this.onTapHeader,
  });

  final PlannerDayAgenda day;
  final PlannerSnapshot snapshot;
  final ThemeData theme;
  final TaskspaceColors tokens;
  final MaterialLocalizations localizations;
  final bool showClasses;
  final VoidCallback onTapHeader;

  @override
  Widget build(BuildContext context) {
    final classes = showClasses ? day.classes : const <ClassScheduleEntry>[];
    final total = classes.length + day.tasks.length;
    final weekdayName = Weekday.fromIso(day.date.weekday).shortLabel;
    final shortDate = localizations.formatShortMonthDay(day.date);

    return TaskspaceCard(
      padding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: total == 0 ? 10 : 12,
      ),
      borderColor: day.isToday
          ? theme.colorScheme.primary.withValues(alpha: 0.45)
          : tokens.cardBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTapHeader,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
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
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (total > 0) ...[
            const SizedBox(height: 8),
            for (var i = 0; i < classes.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _CompactWeekClassRow(
                entry: classes[i],
                inProgress:
                    day.isToday &&
                    classes[i].startMinutes <= snapshot.nowMinutes &&
                    snapshot.nowMinutes < classes[i].endMinutes,
              ),
            ],
            if (classes.isNotEmpty && day.tasks.isNotEmpty)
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
                dayRoleLabel: day.taskRoleOnDay(day.tasks[i])?.label,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _CompactWeekClassRow extends StatelessWidget {
  const _CompactWeekClassRow({required this.entry, required this.inProgress});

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

    return Material(
      color: inProgress ? tokens.activeHighlightBg : tokens.subtleSurface,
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
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.subjectName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          if (inProgress) ...[
                            const SizedBox(width: 8),
                            StatusPill(
                              label: 'NOW',
                              backgroundColor: theme.colorScheme.primary,
                              foregroundColor: theme.colorScheme.onPrimary,
                            ),
                          ],
                        ],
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

class _MonthCalendarGrid extends StatelessWidget {
  const _MonthCalendarGrid({
    required this.visibleMonth,
    required this.selectedDate,
    required this.scope,
    required this.snapshot,
    required this.onSelectDate,
  });

  final DateTime visibleMonth;
  final DateTime selectedDate;
  final _AgendaScope scope;
  final PlannerSnapshot snapshot;
  final ValueChanged<DateTime> onSelectDate;

  static const _headers = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final days = monthCalendarDays(visibleMonth);
    final activeWeekStart = startOfWeek(selectedDate);
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final cellHeight = 38 * textScale.clamp(1.0, 1.35);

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
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 2,
            crossAxisSpacing: 2,
            mainAxisExtent: cellHeight,
          ),
          itemCount: days.length,
          itemBuilder: (context, index) {
            final date = days[index];
            final inMonth =
                date.month == visibleMonth.month &&
                date.year == visibleMonth.year;
            final isSelectedDay =
                scope == _AgendaScope.day && date == selectedDate;
            final inActiveWeek =
                scope == _AgendaScope.week &&
                startOfWeek(date) == activeWeekStart;
            final isMonthAnchor =
                scope == _AgendaScope.monthTasks && date == selectedDate;
            final isToday = date == snapshot.today;
            final markers = snapshot.markersFor(date);

            final Color bgColor;
            if (isSelectedDay) {
              bgColor = theme.colorScheme.primary;
            } else if (isToday) {
              bgColor = theme.colorScheme.primaryContainer;
            } else if (inActiveWeek) {
              bgColor = theme.colorScheme.primaryContainer.withValues(
                alpha: 0.42,
              );
            } else {
              bgColor = Colors.transparent;
            }

            final BorderSide borderSide = isMonthAnchor && !isToday
                ? BorderSide(
                    color: theme.colorScheme.primary.withValues(alpha: 0.45),
                  )
                : BorderSide.none;

            final BorderRadius cellRadius =
                inActiveWeek && !isSelectedDay && !isToday
                ? BorderRadius.horizontal(
                    left: date.weekday == DateTime.monday
                        ? const Radius.circular(10)
                        : Radius.zero,
                    right: date.weekday == DateTime.sunday
                        ? const Radius.circular(10)
                        : Radius.zero,
                  )
                : BorderRadius.circular(10);

            return Semantics(
              button: true,
              selected: isSelectedDay,
              label: _daySemanticsLabel(localizations, date, markers, isToday),
              onTap: () {
                HapticFeedback.selectionClick();
                onSelectDate(date);
              },
              child: ExcludeSemantics(
                child: Material(
                  color: bgColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: cellRadius,
                    side: borderSide,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onSelectDate(date);
                    },
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '${date.day}',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: isSelectedDay
                                    ? theme.colorScheme.onPrimary
                                    : isToday
                                    ? theme.colorScheme.primary
                                    : inMonth
                                    ? theme.colorScheme.onSurface
                                    : theme.colorScheme.onSurfaceVariant
                                          .withValues(alpha: 0.42),
                                fontWeight: isSelectedDay || isToday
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
                              selected: isSelectedDay,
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
                        else if (entry.reminderMinutesBefore != null &&
                            entry.reminderMinutesBefore! >= 0)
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
    required this.isWeekHighlighted,
    required this.isToday,
    required this.markers,
    required this.onTap,
  });

  final DateTime date;
  final String letter;
  final bool isSelected;
  final bool isWeekHighlighted;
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
        : isToday
        ? theme.colorScheme.primaryContainer
        : isWeekHighlighted
        ? theme.colorScheme.primaryContainer.withValues(alpha: 0.35)
        : tokens.subtleSurface;
    final fg = isSelected
        ? theme.colorScheme.onPrimary
        : (isToday ? theme.colorScheme.primary : theme.colorScheme.onSurface);

    return Semantics(
      button: true,
      selected: isSelected,
      label: _daySemanticsLabel(localizations, date, markers, isToday),
      onTap: onTap,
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
