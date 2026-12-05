import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/reminder.dart';
import '../../../../domain/models/task_organization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../../organization/view_models/organization_providers.dart';
import '../../organization/views/task_organization_fields.dart';
import '../../settings/view_models/settings_providers.dart';
import '../view_models/task_providers.dart';
import 'task_format.dart';

class TaskFormScreen extends ConsumerStatefulWidget {
  const TaskFormScreen({
    this.task,
    this.initialGroup,
    this.initialDueAt,
    super.key,
  });

  final PlannerTask? task;
  final OrganizationItem? initialGroup;
  final DateTime? initialDueAt;

  @override
  ConsumerState<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends ConsumerState<TaskFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _notes;
  TaskPriority _priority = TaskPriority.medium;
  DateTime? _dueAt;
  DateTime? _doAt;
  bool _saveAttempted = false;
  int? _subjectId;
  int? _folderId;
  late Set<int> _labelIds;
  int? _reminderMinutesBefore;
  TaskRepeat? _repeat;

  bool get _canRepeat =>
      widget.task?.isCompleted != true &&
      widget.task?.isBrightspaceImported != true;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.task?.title ?? '');
    _notes = TextEditingController(text: widget.task?.notes ?? '');
    _priority = widget.task?.priority ?? TaskPriority.medium;
    _dueAt = widget.task?.dueAt ?? widget.initialDueAt;
    _doAt = widget.task?.doAt;
    _subjectId = widget.task?.subjectId;
    _folderId = widget.task?.folderId;
    _labelIds = {...?widget.task?.labelIds};
    _reminderMinutesBefore = normalizeTaskReminderForDeadline(
      _dueAt,
      widget.task?.reminderMinutesBefore,
    );
    _repeat = widget.task?.repeat;
    final group = widget.initialGroup;
    if (widget.task == null && group != null) {
      switch (group.kind) {
        case OrganizationKind.subject:
          _subjectId = group.id;
        case OrganizationKind.folder:
          _folderId = group.id;
        case OrganizationKind.label:
          _labelIds.add(group.id);
      }
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final current = _dueAt ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 100, 12, 31),
    );
    if (date == null || !mounted) return;
    setState(() {
      _dueAt = DateTime(
        date.year,
        date.month,
        date.day,
        _dueAt?.hour ?? 23,
        _dueAt?.minute ?? 59,
      );
    });
  }

  Future<void> _pickTime() async {
    final dueAt = _dueAt;
    if (dueAt == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(dueAt),
    );
    if (time == null || !mounted) return;
    setState(() {
      _dueAt = DateTime(
        dueAt.year,
        dueAt.month,
        dueAt.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _pickDoDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _doAt ?? _dueAt ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 100, 12, 31),
    );
    if (date == null || !mounted) return;
    setState(() {
      _doAt = DateTime(date.year, date.month, date.day);
    });
  }

  Future<void> _save() async {
    if (ref.read(taskActionsProvider).isLoading) return;
    if (!_formKey.currentState!.validate()) return;
    final catalog = ref.read(organizationCatalogProvider).asData?.value;
    if (catalog == null) return;
    _saveAttempted = true;
    final draft = TaskDraft(
      title: _title.text,
      notes: _notes.text,
      dueAt: _dueAt,
      doAt: _doAt,
      priority: _priority,
      subjectId: catalog.nameOf(OrganizationKind.subject, _subjectId) == null
          ? null
          : _subjectId,
      folderId: catalog.nameOf(OrganizationKind.folder, _folderId) == null
          ? null
          : _folderId,
      labelIds: _labelIds
          .where((id) => catalog.nameOf(OrganizationKind.label, id) != null)
          .toList(),
      reminderMinutesBefore: normalizeTaskReminderForDeadline(
        _dueAt,
        _reminderMinutesBefore,
      ),
      repeat: _canRepeat && _dueAt != null ? _repeat : null,
    );
    final actions = ref.read(taskActionsProvider.notifier);
    int? id;
    if (widget.task == null) {
      id = await actions.createTask(draft);
    } else {
      final saved = await actions.updateTask(widget.task!.id, draft);
      if (saved) id = widget.task!.id;
    }
    if (mounted && id != null) {
      if (widget.task != null && context.canPop()) {
        context.pop();
      } else {
        context.go('/tasks/$id');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final saveState = ref.watch(taskActionsProvider);
    final saving = saveState.isLoading;
    final organizationReady =
        ref.watch(organizationCatalogProvider).asData != null;
    final prefs = ref.watch(appPreferencesProvider);
    final defaultEarlyMinutes = prefs.defaultTaskReminderMinutes;
    final defaultReminderLabel =
        defaultEarlyMinutes == null || defaultEarlyMinutes <= 0
        ? 'Default (At deadline)'
        : 'Default (${formatTaskReminderSchedule(defaultEarlyMinutes)})';
    final effectiveReminderValue = normalizeTaskReminderForDeadline(
      _dueAt,
      _reminderMinutesBefore,
    );

    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.task == null ? 'New task' : 'Edit task'),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TaskspaceCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  TextFormField(
                                    key: const ValueKey('task-title'),
                                    controller: _title,
                                    enabled: !saving,
                                    decoration: const InputDecoration(
                                      labelText: 'Title',
                                    ),
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    textInputAction: TextInputAction.next,
                                    validator: TaskDraft.validateTitle,
                                  ),
                                  const SizedBox(height: 16),
                                  TaskspaceDropdownField<TaskPriority>(
                                    value: _priority,
                                    decoration: const InputDecoration(
                                      labelText: 'Priority',
                                    ),
                                    items: [
                                      for (final priority
                                          in TaskPriority.values)
                                        DropdownMenuItem(
                                          value: priority,
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 8,
                                                height: 8,
                                                decoration: BoxDecoration(
                                                  color: switch (priority) {
                                                    TaskPriority.high =>
                                                      TaskspaceColors.of(
                                                        context,
                                                      ).highPriorityFg,
                                                    TaskPriority.medium =>
                                                      TaskspaceColors.of(
                                                        context,
                                                      ).mediumPriorityFg,
                                                    TaskPriority.low =>
                                                      TaskspaceColors.of(
                                                        context,
                                                      ).lowPriorityFg,
                                                  },
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  priority.label,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                    onChanged: saving
                                        ? null
                                        : (value) => setState(
                                            () => _priority = value!,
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
                                    'Due date',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(formatDeadline(context, _dueAt)),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed: saving ? null : _pickDate,
                                        icon: const Icon(
                                          Icons.calendar_today_outlined,
                                          size: 16,
                                        ),
                                        label: Text(
                                          _dueAt == null
                                              ? 'Add date'
                                              : 'Change date',
                                        ),
                                      ),
                                      if (_dueAt != null) ...[
                                        OutlinedButton.icon(
                                          onPressed: saving ? null : _pickTime,
                                          icon: const Icon(
                                            Icons.schedule,
                                            size: 16,
                                          ),
                                          label: const Text('Change time'),
                                        ),
                                        TextButton(
                                          onPressed: saving
                                              ? null
                                              : () => setState(() {
                                                  _dueAt = null;
                                                  _reminderMinutesBefore =
                                                      normalizeTaskReminderForDeadline(
                                                        null,
                                                        _reminderMinutesBefore,
                                                      );
                                                  _repeat = null;
                                                }),
                                          child: const Text('Remove deadline'),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  const Divider(),
                                  const SizedBox(height: 14),
                                  Text(
                                    'Do date',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _doAt == null
                                        ? 'Not set'
                                        : formatDoDate(context, _doAt!),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed: saving ? null : _pickDoDate,
                                        icon: const Icon(
                                          Icons.event_available_outlined,
                                          size: 16,
                                        ),
                                        label: Text(
                                          _doAt == null
                                              ? 'Set do date'
                                              : 'Change do date',
                                        ),
                                      ),
                                      if (_doAt != null)
                                        TextButton(
                                          onPressed: saving
                                              ? null
                                              : () => setState(
                                                  () => _doAt = null,
                                                ),
                                          child: const Text('Remove do date'),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  TaskspaceDropdownField<int?>(
                                    fieldKey: ValueKey((
                                      'task-reminder',
                                      _dueAt != null,
                                      effectiveReminderValue,
                                      prefs.defaultTaskReminderMinutes,
                                    )),
                                    value: effectiveReminderValue,
                                    decoration: InputDecoration(
                                      labelText: 'Reminder',
                                      prefixIcon: Icon(
                                        effectiveReminderValue ==
                                                reminderMutedSentinel
                                            ? Icons.notifications_off_outlined
                                            : Icons.notifications_none_outlined,
                                        size: 19,
                                      ),
                                      helperText: _dueAt == null
                                          ? 'Set a deadline to enable a reminder.'
                                          : null,
                                    ),
                                    items: [
                                      DropdownMenuItem<int?>(
                                        value: null,
                                        child: Text(
                                          defaultReminderLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const DropdownMenuItem<int?>(
                                        value: reminderMutedSentinel,
                                        child: Text('Off'),
                                      ),
                                      for (final minutes in taskReminderPresets)
                                        DropdownMenuItem<int?>(
                                          value: minutes,
                                          child: Text(
                                            formatTaskReminderSchedule(minutes),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      if (effectiveReminderValue != null &&
                                          effectiveReminderValue !=
                                              reminderMutedSentinel &&
                                          !taskReminderPresets.contains(
                                            effectiveReminderValue,
                                          ))
                                        DropdownMenuItem<int?>(
                                          value: effectiveReminderValue,
                                          child: Text(
                                            formatTaskReminderSchedule(
                                              effectiveReminderValue,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                    ],
                                    onChanged: saving || _dueAt == null
                                        ? null
                                        : (value) => setState(
                                            () =>
                                                _reminderMinutesBefore = value,
                                          ),
                                  ),
                                  if (_canRepeat && _dueAt != null) ...[
                                    const SizedBox(height: 16),
                                    TaskspaceDropdownField<TaskRepeat>(
                                      fieldKey: const ValueKey('task-repeat'),
                                      value: _repeat,
                                      decoration: const InputDecoration(
                                        labelText: 'Repeat',
                                        prefixIcon: Icon(
                                          Icons.repeat,
                                          size: 19,
                                        ),
                                        helperText: 'The next task appears when you complete this one.',
                                        helperMaxLines: 3,
                                      ),
                                      items: [
                                        const DropdownMenuItem<TaskRepeat>(
                                          child: Text('Does not repeat'),
                                        ),
                                        for (final repeat in TaskRepeat.values)
                                          DropdownMenuItem(
                                            value: repeat,
                                            child: Text(repeat.label),
                                          ),
                                      ],
                                      onChanged: saving
                                          ? null
                                          : (value) =>
                                                setState(() => _repeat = value),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            TaskspaceCard(
                              child: TaskOrganizationFields(
                                subjectId: _subjectId,
                                folderId: _folderId,
                                labelIds: _labelIds,
                                enabled: !saving,
                                onSubjectChanged: (value) =>
                                    setState(() => _subjectId = value),
                                onFolderChanged: (value) =>
                                    setState(() => _folderId = value),
                                onLabelChanged: (id, selected) => setState(() {
                                  if (selected) {
                                    _labelIds.add(id);
                                  } else {
                                    _labelIds.remove(id);
                                  }
                                }),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TaskspaceCard(
                              child: TextFormField(
                                key: const ValueKey('task-notes'),
                                controller: _notes,
                                enabled: !saving,
                                minLines: 4,
                                maxLines: 8,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                decoration: const InputDecoration(
                                  labelText: 'Notes',
                                  alignLabelWithHint: true,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            if (_saveAttempted && saveState.hasError) ...[
                              Text(
                                'Could not save the task. Try again.',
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
                      child: ResponsiveActionRow(
                        first: OutlinedButton(
                          onPressed: saving
                              ? null
                              : () {
                                  if (context.canPop()) {
                                    context.pop();
                                  } else {
                                    context.go('/tasks');
                                  }
                                },
                          child: const Text(
                            'Cancel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        second: FilledButton.icon(
                          onPressed: saving || !organizationReady
                              ? null
                              : _save,
                          icon: saving
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check, size: 18),
                          label: Text(
                            saving
                                ? 'Saving…'
                                : widget.task == null
                                ? 'Create task'
                                : 'Save changes',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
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
