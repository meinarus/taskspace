import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/class_schedule.dart';
import '../../../../domain/models/reminder.dart';
import '../../../../domain/models/task_organization.dart';
import '../../organization/view_models/organization_providers.dart';
import '../../organization/views/organization_screen.dart';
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
    _endMinutes = existing?.endMinutes ?? 10 * 60;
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
    setState(() {
      _startMinutes = minutesFromTimeOfDay(picked);
    });
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: timeOfDayFromMinutes(_endMinutes),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _endMinutes = minutesFromTimeOfDay(picked);
    });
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
      if (saved && mounted) context.pop();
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
      if (ids != null && mounted) context.pop();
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actionState = ref.watch(scheduleActionsProvider);
    final saving = actionState.isLoading;
    final catalogAsync = ref.watch(organizationCatalogProvider);
    final catalog = catalogAsync.asData?.value;
    final subjects = catalog?.ofKind(OrganizationKind.subject) ?? const [];
    final selectedSubjectId =
        catalog != null &&
            catalog.nameOf(OrganizationKind.subject, _subjectId) != null
        ? _subjectId
        : null;
    final timeError = _submitted
        ? ClassScheduleDraft.validateTimeRange(_startMinutes, _endMinutes)
        : null;
    final dayError = _submitted && _days.isEmpty
        ? 'Select at least one day.'
        : null;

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
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (catalogAsync.isLoading && catalog == null)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 16),
                          child: LinearProgressIndicator(),
                        )
                      else if (catalogAsync.hasError && catalog == null) ...[
                        const Text('Could not load subjects.'),
                        TextButton(
                          onPressed: () =>
                              ref.invalidate(organizationCatalogProvider),
                          child: const Text('Try again'),
                        ),
                        const SizedBox(height: 16),
                      ] else ...[
                        DropdownButtonFormField<int>(
                          key: ValueKey((
                            'schedule-subject',
                            selectedSubjectId,
                          )),
                          initialValue: selectedSubjectId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Subject',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final item in subjects)
                              DropdownMenuItem(
                                value: item.id,
                                child: Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          validator: ClassScheduleDraft.validateSubject,
                          onChanged: saving
                              ? null
                              : (value) => setState(() => _subjectId = value),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: saving
                                ? null
                                : () => _createSubject(subjects),
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('New subject'),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        _isEditing ? 'Day' : 'Days',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final day in Weekday.values)
                            FilterChip(
                              key: ValueKey('schedule-day-${day.name}'),
                              label: Text(day.shortLabel),
                              selected: _days.contains(day),
                              onSelected: saving
                                  ? null
                                  : (selected) => setState(() {
                                      if (_isEditing) {
                                        _days = {day};
                                      } else if (selected) {
                                        _days = {..._days, day};
                                      } else {
                                        _days = {..._days}..remove(day);
                                      }
                                    }),
                            ),
                        ],
                      ),
                      if (dayError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          dayError,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Text('Class time', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('schedule-start-time'),
                            onPressed: saving ? null : _pickStartTime,
                            icon: const Icon(Icons.schedule),
                            label: Text(
                              'Start: ${formatScheduleTime(context, _startMinutes)}',
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const Key('schedule-end-time'),
                            onPressed: saving ? null : _pickEndTime,
                            icon: const Icon(Icons.schedule_outlined),
                            label: Text(
                              'End: ${formatScheduleTime(context, _endMinutes)}',
                            ),
                          ),
                        ],
                      ),
                      if (timeError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          timeError,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ],
                      const SizedBox(height: 24),
                      TextFormField(
                        key: const ValueKey('schedule-location'),
                        controller: _location,
                        enabled: !saving,
                        decoration: const InputDecoration(
                          labelText: 'Location (optional)',
                          hintText: 'e.g. Room 302 or Online',
                          border: OutlineInputBorder(),
                        ),
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.done,
                      ),
                      const SizedBox(height: 24),
                      DropdownButtonFormField<int?>(
                        key: ValueKey((
                          'schedule-reminder',
                          _reminderMinutesBefore,
                        )),
                        initialValue: _reminderMinutesBefore,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Reminder',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('No reminder'),
                          ),
                          for (final minutes in classReminderPresets)
                            DropdownMenuItem<int?>(
                              value: minutes,
                              child: Text(
                                formatReminderOffset(
                                  minutes,
                                  atZeroLabel: 'At class time',
                                ),
                              ),
                            ),
                          if (_reminderMinutesBefore != null &&
                              !classReminderPresets.contains(
                                _reminderMinutesBefore,
                              ))
                            DropdownMenuItem<int?>(
                              value: _reminderMinutesBefore,
                              child: Text(
                                formatReminderOffset(
                                  _reminderMinutesBefore,
                                  atZeroLabel: 'At class time',
                                ),
                              ),
                            ),
                        ],
                        onChanged: saving
                            ? null
                            : (value) => setState(
                                () => _reminderMinutesBefore = value,
                              ),
                      ),
                      if (_saveAttempted && actionState.hasError) ...[
                        const SizedBox(height: 16),
                        Text(
                          'Could not save the class schedule. Try again.',
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ],
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: saving || catalog == null ? null : _save,
                        child: Text(
                          saving
                              ? 'Saving…'
                              : _isEditing
                              ? 'Save changes'
                              : 'Add class',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
