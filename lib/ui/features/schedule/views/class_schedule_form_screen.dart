import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/class_schedule.dart';
import '../../../../domain/models/reminder.dart';
import '../../../../domain/models/task_organization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../../organization/view_models/organization_providers.dart';
import '../../organization/views/organization_screen.dart';
import '../../settings/view_models/settings_providers.dart';
import '../view_models/schedule_providers.dart';
import 'schedule_format.dart';

class ClassScheduleFormScreen extends ConsumerStatefulWidget {
  const ClassScheduleFormScreen({this.schedule, super.key});

  final ClassScheduleEntry? schedule;

  @override
  ConsumerState<ClassScheduleFormScreen> createState() =>
      _ClassScheduleFormScreenState();
}

class _ClassScheduleFormScreenState
    extends ConsumerState<ClassScheduleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _location;
  int? _subjectId;
  late Set<Weekday> _days;
  late int _startMinutes;
  late int _endMinutes;
  int? _reminderMinutesBefore;
  bool _submitted = false;
  bool _saveAttempted = false;

  bool get _isEditing => widget.schedule != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.schedule;
    _subjectId = existing?.subjectId;
    _days = existing == null ? {Weekday.monday} : {existing.day};
    _startMinutes = existing?.startMinutes ?? 9 * 60;
    _endMinutes = existing?.endMinutes ?? 10 * 60 + 30;
    _reminderMinutesBefore = existing?.reminderMinutesBefore;
    _location = TextEditingController(text: existing?.location ?? '');
  }

  @override
  void dispose() {
    _location.dispose();
    super.dispose();
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: timeOfDayFromMinutes(_startMinutes),
    );
    if (picked == null || !mounted) return;
    setState(() => _startMinutes = minutesFromTimeOfDay(picked));
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: timeOfDayFromMinutes(_endMinutes),
    );
    if (picked == null || !mounted) return;
    setState(() => _endMinutes = minutesFromTimeOfDay(picked));
  }

  Future<void> _createSubject(List<OrganizationItem> currentSubjects) async {
    final existingIds = currentSubjects.map((item) => item.id).toSet();
    await showOrganizationEditor(context, OrganizationKind.subject);
    if (!mounted) return;
    final catalog = ref.read(organizationCatalogProvider).asData?.value;
    if (catalog == null) return;
    final added = catalog
        .ofKind(OrganizationKind.subject)
        .where((item) => !existingIds.contains(item.id))
        .toList();
    if (added.length == 1) {
      setState(() => _subjectId = added.single.id);
    }
  }

  Future<void> _save() async {
    if (ref.read(scheduleActionsProvider).isLoading) return;
    setState(() => _submitted = true);
    final catalog = ref.read(organizationCatalogProvider).asData?.value;
    if (catalog == null) return;
    final validSubjectId =
        catalog.nameOf(OrganizationKind.subject, _subjectId) == null
        ? null
        : _subjectId;
    final formValid = _formKey.currentState!.validate();
    final subjectError = ClassScheduleDraft.validateSubject(validSubjectId);
    final timeError = ClassScheduleDraft.validateTimeRange(
      _startMinutes,
      _endMinutes,
    );
    if (!formValid ||
        subjectError != null ||
        timeError != null ||
        _days.isEmpty) {
      return;
    }

    _saveAttempted = true;
    final actions = ref.read(scheduleActionsProvider.notifier);
    if (_isEditing) {
      final saved = await actions.updateSchedule(
        widget.schedule!.id,
        ClassScheduleDraft(
          subjectId: validSubjectId,
          day: _days.first,
          startMinutes: _startMinutes,
          endMinutes: _endMinutes,
          location: _location.text,
          reminderMinutesBefore: _reminderMinutesBefore,
        ),
      );
      if (saved && mounted) {
        HapticFeedback.lightImpact();
        context.pop();
      }
    } else {
      final orderedDays = Weekday.values.where(_days.contains).toList();
      final ids = await actions.createSchedules([
        for (final day in orderedDays)
          ClassScheduleDraft(
            subjectId: validSubjectId,
            day: day,
            startMinutes: _startMinutes,
            endMinutes: _endMinutes,
            location: _location.text,
            reminderMinutesBefore: _reminderMinutesBefore,
          ),
      ]);
      if (ids != null && mounted) {
        HapticFeedback.lightImpact();
        context.pop();
      }
    }
  }

  Future<void> _delete() async {
    final existing = widget.schedule;
    if (existing == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete class?'),
        content: Text(
          'Remove ${existing.subjectName} on ${existing.day.label} from your schedule?',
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
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _saveAttempted = true;
    final deleted = await ref
        .read(scheduleActionsProvider.notifier)
        .deleteSchedule(existing.id);
    if (deleted && mounted) context.pop();
  }

  String _repeatSummary() {
    final ordered = Weekday.values.where(_days.contains).toList();
    if (ordered.isEmpty) return 'Select at least one day';
    if (ordered.length == 1) return 'Repeats every ${ordered.single.label}';
    if (ordered.length == 2) {
      return 'Repeats every ${ordered[0].label} & ${ordered[1].label}';
    }
    return 'Repeats on ${ordered.map((d) => d.shortLabel).join(', ')}';
  }

  ClassScheduleEntry? _findOverlap(List<ClassScheduleEntry> existing) {
    if (_endMinutes <= _startMinutes || _days.isEmpty) return null;
    for (final entry in existing) {
      if (_isEditing && entry.id == widget.schedule!.id) continue;
      if (!_days.contains(entry.day)) continue;
      final overlaps =
          _startMinutes < entry.endMinutes && entry.startMinutes < _endMinutes;
      if (overlaps) return entry;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final actionState = ref.watch(scheduleActionsProvider);
    final saving = actionState.isLoading;
    final catalogState = ref.watch(organizationCatalogProvider);
    final prefs = ref.watch(appPreferencesProvider);
    final existingSchedules =
        ref.watch(schedulesProvider).asData?.value ?? const [];
    final defaultClassMinutes = prefs.defaultClassReminderMinutes;
    final defaultClassChipLabel = defaultClassMinutes == null
        ? 'Default (Manual only)'
        : 'Default (${formatReminderChip(defaultClassMinutes)})';
    final effectiveClassMinutes = resolveEffectiveReminderMinutes(
      _reminderMinutesBefore,
      defaultClassMinutes,
    );
    final classReminderSubtitle = switch (_reminderMinutesBefore) {
      reminderMutedSentinel => 'Off',
      final minutes? => formatReminderOffset(
        minutes,
        atZeroLabel: 'At class time',
      ),
      null when defaultClassMinutes != null =>
        '${formatReminderOffset(defaultClassMinutes, atZeroLabel: 'At class time')} (default)',
      null => 'Off (Manual only in Settings)',
    };
    const presetOptions = [0, ...classReminderPresets];
    final hasCustomNonPreset =
        _reminderMinutesBefore != null &&
        _reminderMinutesBefore != reminderMutedSentinel &&
        !presetOptions.contains(_reminderMinutesBefore);

    final catalog = catalogState.asData?.value;
    final subjects =
        catalog?.ofKind(OrganizationKind.subject) ?? const <OrganizationItem>[];
    final validSubjectId =
        catalog?.nameOf(OrganizationKind.subject, _subjectId) == null
        ? null
        : _subjectId;
    final subjectError = _submitted
        ? ClassScheduleDraft.validateSubject(validSubjectId)
        : null;
    final timeError = _submitted
        ? ClassScheduleDraft.validateTimeRange(_startMinutes, _endMinutes)
        : null;
    final dayError = _submitted && _days.isEmpty
        ? 'Select at least one day.'
        : null;
    final durationMinutes = _endMinutes - _startMinutes;
    final overlap = _findOverlap(existingSchedules);

    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEditing ? 'Edit class' : 'Add class'),
          actions: [
            if (_isEditing)
              IconButton(
                tooltip: 'Delete class',
                icon: const Icon(Icons.delete_outline),
                onPressed: saving ? null : _delete,
              ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TaskspaceCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      Text(
                                        'Subject',
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      TextButton.icon(
                                        onPressed: saving || catalog == null
                                            ? null
                                            : () => _createSubject(subjects),
                                        icon: const Icon(Icons.add, size: 16),
                                        label: const Text('New subject'),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  if (catalogState.isLoading)
                                    const LinearProgressIndicator()
                                  else if (catalogState.hasError)
                                    TextButton(
                                      onPressed: () => ref.invalidate(
                                        organizationCatalogProvider,
                                      ),
                                      child: const Text(
                                        'Could not load subjects. Try again',
                                      ),
                                    )
                                  else
                                    TaskspaceDropdownField<int>(
                                      fieldKey: ValueKey((
                                        'schedule-subject',
                                        validSubjectId,
                                        subjects.length,
                                      )),
                                      value: validSubjectId,
                                      decoration: InputDecoration(
                                        hintText: subjects.isEmpty
                                            ? 'Add a subject first'
                                            : 'Select subject',
                                        errorText: subjectError,
                                      ),
                                      items: [
                                        for (final item in subjects)
                                          DropdownMenuItem(
                                            value: item.id,
                                            child: Row(
                                              children: [
                                                Container(
                                                  width: 8,
                                                  height: 8,
                                                  decoration: BoxDecoration(
                                                    color: tokens.subjectColor(
                                                      item.id,
                                                    ),
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    item.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                      onChanged: saving || subjects.isEmpty
                                          ? null
                                          : (value) => setState(
                                              () => _subjectId = value,
                                            ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            TaskspaceCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Schedule',
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _isEditing ? 'Day' : 'Meeting days',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final day in Weekday.values)
                                        _DayTile(
                                          key: ValueKey(
                                            'schedule-day-${day.name}',
                                          ),
                                          label: day.shortLabel,
                                          selected: _days.contains(day),
                                          enabled: !saving,
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            setState(() {
                                              if (_isEditing) {
                                                _days = {day};
                                              } else if (!_days.remove(day)) {
                                                _days.add(day);
                                              }
                                            });
                                          },
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    dayError ?? _repeatSummary(),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: dayError != null
                                          ? theme.colorScheme.error
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  ResponsiveActionRow(
                                    first: _TimeFieldCard(
                                      key: const Key('schedule-start-time'),
                                      label: 'START TIME',
                                      value: formatScheduleTime(
                                        context,
                                        _startMinutes,
                                      ),
                                      onTap: saving ? null : _pickStartTime,
                                    ),
                                    second: _TimeFieldCard(
                                      key: const Key('schedule-end-time'),
                                      label: 'END TIME',
                                      value: formatScheduleTime(
                                        context,
                                        _endMinutes,
                                      ),
                                      onTap: saving ? null : _pickEndTime,
                                    ),
                                  ),
                                  if (timeError != null) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      timeError,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: theme.colorScheme.error,
                                          ),
                                    ),
                                  ] else if (durationMinutes > 0) ...[
                                    const SizedBox(height: 10),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: StatusPill(
                                        label:
                                            'Duration: ${formatDurationMinutes(durationMinutes)}',
                                        backgroundColor: tokens.subtleSurface,
                                        foregroundColor:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                  if (overlap != null) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: tokens.warningBg,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.info_outline,
                                            size: 16,
                                            color: tokens.warningFg,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'Overlaps with ${overlap.subjectName} '
                                              '(${overlap.day.shortLabel}, '
                                              '${formatScheduleTimeRange(context, overlap.startMinutes, overlap.endMinutes)})',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: tokens.warningFg,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            TaskspaceCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Location',
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 10),
                                  TextFormField(
                                    key: const ValueKey('schedule-location'),
                                    controller: _location,
                                    enabled: !saving,
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    decoration: const InputDecoration(
                                      hintText: 'Room, building, or online',
                                      prefixIcon: Icon(
                                        Icons.meeting_room_outlined,
                                        size: 19,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            TaskspaceCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          color: effectiveClassMinutes == null
                                              ? tokens.subtleSurface
                                              : theme
                                                    .colorScheme
                                                    .primaryContainer,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Icon(
                                          effectiveClassMinutes == null
                                              ? Icons.notifications_off_outlined
                                              : Icons
                                                    .notifications_active_outlined,
                                          size: 19,
                                          color: effectiveClassMinutes == null
                                              ? theme
                                                    .colorScheme
                                                    .onSurfaceVariant
                                              : theme.colorScheme.primary,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Class reminder',
                                              style: theme.textTheme.titleSmall,
                                            ),
                                            Text(
                                              classReminderSubtitle,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      ChoiceChip(
                                        key: const ValueKey(
                                          'schedule-reminder-default',
                                        ),
                                        showCheckmark: false,
                                        label: Text(defaultClassChipLabel),
                                        selected:
                                            _reminderMinutesBefore == null,
                                        onSelected: saving
                                            ? null
                                            : (_) => setState(
                                                () => _reminderMinutesBefore =
                                                    null,
                                              ),
                                      ),
                                      ChoiceChip(
                                        key: const ValueKey(
                                          'schedule-reminder-off',
                                        ),
                                        showCheckmark: false,
                                        label: const Text('Off'),
                                        selected:
                                            _reminderMinutesBefore ==
                                            reminderMutedSentinel,
                                        onSelected: saving
                                            ? null
                                            : (_) => setState(
                                                () => _reminderMinutesBefore =
                                                    reminderMutedSentinel,
                                              ),
                                      ),
                                      for (final minutes in presetOptions)
                                        ChoiceChip(
                                          key: ValueKey(
                                            'schedule-reminder-$minutes',
                                          ),
                                          showCheckmark: false,
                                          label: Text(
                                            formatReminderChip(minutes),
                                          ),
                                          selected:
                                              _reminderMinutesBefore == minutes,
                                          onSelected: saving
                                              ? null
                                              : (_) => setState(
                                                  () => _reminderMinutesBefore =
                                                      minutes,
                                                ),
                                        ),
                                      if (hasCustomNonPreset)
                                        ChoiceChip(
                                          key: ValueKey(
                                            'schedule-reminder-$_reminderMinutesBefore',
                                          ),
                                          showCheckmark: false,
                                          label: Text(
                                            formatReminderChip(
                                              _reminderMinutesBefore!,
                                            ),
                                          ),
                                          selected: true,
                                          onSelected: saving ? null : (_) {},
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (_saveAttempted && actionState.hasError) ...[
                              const SizedBox(height: 14),
                              Text(
                                'Could not save the class. Try again.',
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: saving ? null : () => context.pop(),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: saving || catalog == null
                                  ? null
                                  : _save,
                              icon: saving
                                  ? const SizedBox.square(
                                      dimension: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.check, size: 18),
                              label: Text(saving ? 'Saving…' : 'Save'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    return Material(
      color: selected ? theme.colorScheme.primary : tokens.subtleSurface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: enabled ? onTap : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 46, minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: selected
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurface,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: selected
                        ? theme.colorScheme.onPrimary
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
  }
}

class _TimeFieldCard extends StatelessWidget {
  const _TimeFieldCard({
    required this.label,
    required this.value,
    required this.onTap,
    super.key,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    return TaskspaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      radius: 14,
      backgroundColor: tokens.subtleSurface,
      borderColor: tokens.cardBorder,
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.schedule_rounded,
            size: 18,
            color: theme.colorScheme.primary,
          ),
        ],
      ),
    );
  }
}
