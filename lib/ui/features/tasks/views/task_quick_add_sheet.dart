import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/reminder.dart';
import '../../../../domain/models/task_organization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../../organization/view_models/organization_providers.dart';
import '../../settings/view_models/settings_providers.dart';
import '../view_models/task_providers.dart';

Future<int?> showQuickAddTaskSheet(
  BuildContext context, {
  DateTime? initialDueAt,
  DateTime? initialDoAt,
  OrganizationItem? initialGroup,
}) {
  return showModalBottomSheet<int?>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _KeyboardInsetPadding(
      child: _QuickAddTaskSheet(
        initialDueAt: initialDueAt,
        initialDoAt: initialDoAt,
        initialGroup: initialGroup,
      ),
    ),
  );
}

class _KeyboardInsetPadding extends StatelessWidget {
  const _KeyboardInsetPadding({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: child,
    );
  }
}

class _QuickAddTaskSheet extends ConsumerStatefulWidget {
  const _QuickAddTaskSheet({
    this.initialDueAt,
    this.initialDoAt,
    this.initialGroup,
  });

  final DateTime? initialDueAt;
  final DateTime? initialDoAt;
  final OrganizationItem? initialGroup;

  @override
  ConsumerState<_QuickAddTaskSheet> createState() => _QuickAddTaskSheetState();
}

class _QuickAddTaskSheetState extends ConsumerState<_QuickAddTaskSheet> {
  final _titleController = TextEditingController();
  final _notesController = TextEditingController();
  final _titleFocusNode = FocusNode();
  Animation<double>? _routeAnimation;
  bool _scheduledInitialFocus = false;

  DateTime? _dueAt;
  DateTime? _doAt;
  TaskPriority _priority = TaskPriority.medium;
  int? _subjectId;
  int? _folderId;
  final Set<int> _labelIds = {};
  int? _reminderMinutesBefore;
  TaskRepeat? _repeat;
  bool _showDetails = false;
  String? _titleError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _dueAt = widget.initialDueAt;
    _doAt = widget.initialDoAt;
    final group = widget.initialGroup;
    if (group != null) {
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_scheduledInitialFocus) return;
    _scheduledInitialFocus = true;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.status == AnimationStatus.completed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _focusTitleIfReady());
    } else {
      _routeAnimation = animation;
      animation.addStatusListener(_handleRouteAnimationStatus);
    }
  }

  void _handleRouteAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
      _routeAnimation = null;
      _focusTitleIfReady();
    }
  }

  void _focusTitleIfReady() {
    if (!mounted) return;
    if (!_titleFocusNode.hasFocus) {
      _titleFocusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
    _titleFocusNode.dispose();
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    _titleFocusNode.unfocus();
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _dueAt ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 100, 12, 31),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: _dueAt != null
          ? TimeOfDay.fromDateTime(_dueAt!)
          : const TimeOfDay(hour: 23, minute: 59),
    );
    if (!mounted) return;
    final resolvedTime = time ?? const TimeOfDay(hour: 23, minute: 59);
    setState(() {
      _dueAt = DateTime(
        date.year,
        date.month,
        date.day,
        resolvedTime.hour,
        resolvedTime.minute,
      );
    });
  }

  Future<void> _pickDoDate() async {
    _titleFocusNode.unfocus();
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

  Future<T?> _showOptionSheet<T>({
    required String title,
    required List<_PickerOption<T>> options,
    required T? current,
    String? emptyMessage,
  }) {
    _titleFocusNode.unfocus();
    return showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        final theme = Theme.of(context);
        final maxHeight = MediaQuery.sizeOf(context).height * 0.72;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                BottomSheetHeader(title: title),
                if (options.isEmpty && emptyMessage != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                    child: Text(
                      emptyMessage,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                      itemCount: options.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 2),
                      itemBuilder: (context, index) {
                        final option = options[index];
                        final selected = option.value == current;
                        return ListTile(
                          selected: selected,
                          leading: option.leading,
                          title: Text(
                            option.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: selected
                              ? Icon(
                                  Icons.check_rounded,
                                  color: theme.colorScheme.primary,
                                )
                              : null,
                          onTap: () => Navigator.pop(context, option.value),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickPriority() async {
    final tokens = TaskspaceColors.of(context);
    final picked = await _showOptionSheet<TaskPriority>(
      title: 'Priority',
      current: _priority,
      options: [
        for (final priority in TaskPriority.values.reversed)
          _PickerOption(
            value: priority,
            label: priority.label,
            leading: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: switch (priority) {
                  TaskPriority.high => tokens.highPriorityFg,
                  TaskPriority.medium => tokens.mediumPriorityFg,
                  TaskPriority.low => tokens.lowPriorityFg,
                },
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
    if (picked != null && mounted) setState(() => _priority = picked);
  }

  Future<void> _pickReminder() async {
    if (_dueAt == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Set a due date first to add a reminder.'),
        ),
      );
      return;
    }
    final defaultMinutes = ref
        .read(appPreferencesProvider)
        .defaultTaskReminderMinutes;
    final defaultLabel = defaultMinutes == null || defaultMinutes <= 0
        ? 'Default (At deadline)'
        : 'Default (${formatTaskReminderSchedule(defaultMinutes)})';
    final picked = await _showOptionSheet<_ReminderChoice>(
      title: 'Reminder',
      current: _ReminderChoice(_reminderMinutesBefore),
      options: [
        _PickerOption(
          value: const _ReminderChoice(null),
          label: defaultLabel,
          leading: const Icon(Icons.notifications_active_outlined, size: 20),
        ),
        const _PickerOption(
          value: _ReminderChoice(reminderMutedSentinel),
          label: 'Off',
          leading: Icon(Icons.notifications_off_outlined, size: 20),
        ),
        for (final minutes in taskReminderPresets)
          _PickerOption(
            value: _ReminderChoice(minutes),
            label: formatTaskReminderSchedule(minutes),
            leading: const Icon(Icons.notifications_none_outlined, size: 20),
          ),
      ],
    );
    if (picked != null && mounted) {
      setState(() => _reminderMinutesBefore = picked.minutesBefore);
    }
  }

  Future<void> _pickSingleGroup(
    OrganizationKind kind,
    List<OrganizationItem> items,
    int? current,
    ValueChanged<int?> onSelected,
  ) async {
    final tokens = TaskspaceColors.of(context);
    final picked = await _showOptionSheet<int>(
      title: kind.heading,
      current: current ?? -1,
      emptyMessage: items.isEmpty
          ? 'No ${kind.heading.toLowerCase()} yet. Add them in Tasks → Organize.'
          : null,
      options: items.isEmpty
          ? const []
          : [
              _PickerOption(
                value: -1,
                label: 'No ${kind.singular}',
                leading: const Icon(Icons.not_interested_outlined, size: 18),
              ),
              for (final item in items)
                _PickerOption(
                  value: item.id,
                  label: item.name,
                  leading: kind == OrganizationKind.subject
                      ? Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: tokens.subjectColor(item.id),
                            shape: BoxShape.circle,
                          ),
                        )
                      : const Icon(Icons.folder_outlined, size: 20),
                ),
            ],
    );
    if (picked != null && mounted) {
      onSelected(picked < 0 ? null : picked);
    }
  }

  Future<void> _pickTags(List<OrganizationItem> tags) async {
    _titleFocusNode.unfocus();
    final draft = {..._labelIds};
    final saved = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          final maxHeight = MediaQuery.sizeOf(context).height * 0.72;
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BottomSheetHeader(title: 'Tags'),
                  if (tags.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                      child: Text(
                        'No tags yet. Add them in Tasks → Organize.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else ...[
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final tag in tags)
                                FilterChip(
                                  label: Text(tag.name),
                                  selected: draft.contains(tag.id),
                                  onSelected: (selected) => setModalState(() {
                                    if (selected) {
                                      draft.add(tag.id);
                                    } else {
                                      draft.remove(tag.id);
                                    }
                                  }),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Done'),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _labelIds
          ..clear()
          ..addAll(draft);
      });
    }
  }

  Future<void> _pickRepeat() async {
    if (_dueAt == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Set a due date first to repeat a task.')),
      );
      return;
    }
    final picked = await _showOptionSheet<int>(
      title: 'Repeat',
      current: _repeat?.index ?? -1,
      options: [
        const _PickerOption(
          value: -1,
          label: 'Does not repeat',
          leading: Icon(Icons.block_outlined, size: 18),
        ),
        for (final option in TaskRepeat.values)
          _PickerOption(
            value: option.index,
            label: option.label,
            leading: const Icon(Icons.repeat, size: 20),
          ),
      ],
    );
    if (picked != null && mounted) {
      setState(() => _repeat = picked < 0 ? null : TaskRepeat.values[picked]);
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    final error = TaskDraft.validateTitle(_titleController.text);
    if (error != null) {
      setState(() => _titleError = error);
      return;
    }
    setState(() {
      _titleError = null;
      _saving = true;
    });

    final catalog =
        ref.read(organizationCatalogProvider).asData?.value ??
        const OrganizationCatalog();
    final draft = TaskDraft(
      title: _titleController.text,
      notes: _notesController.text,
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
      repeat: _dueAt == null ? null : _repeat,
    );

    final id = await ref.read(taskActionsProvider.notifier).createTask(draft);
    if (!mounted) return;
    if (id != null) {
      HapticFeedback.lightImpact();
      Navigator.of(context).pop(id);
    } else {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save task. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(taskActionsProvider);
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final localizations = MaterialLocalizations.of(context);
    final catalog =
        ref.watch(organizationCatalogProvider).asData?.value ??
        const OrganizationCatalog();
    final subjects = catalog.ofKind(OrganizationKind.subject);
    final folders = catalog.ofKind(OrganizationKind.folder);
    final tags = catalog.ofKind(OrganizationKind.label);

    final subjectName = catalog.nameOf(OrganizationKind.subject, _subjectId);
    final folderName = catalog.nameOf(OrganizationKind.folder, _folderId);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const BottomSheetHeader(title: 'Add task'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const ValueKey('quick-task-title'),
                    controller: _titleController,
                    focusNode: _titleFocusNode,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    onChanged: (_) {
                      if (_titleError != null) {
                        setState(() => _titleError = null);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'Task name',
                      errorText: _titleError,
                      fillColor: tokens.card,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _QuickChip(
                          icon: Icons.calendar_today_outlined,
                          label: _dueAt == null
                              ? 'Due date'
                              : localizations.formatShortMonthDay(_dueAt!),
                          selected: _dueAt != null,
                          onTap: _pickDueDate,
                          onClear: _dueAt == null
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
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          icon: Icons.event_available_outlined,
                          label: _doAt == null
                              ? 'Do date'
                              : 'Do ${localizations.formatShortMonthDay(_doAt!)}',
                          selected: _doAt != null,
                          onTap: _pickDoDate,
                          onClear: _doAt == null
                              ? null
                              : () => setState(() => _doAt = null),
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          icon: Icons.flag_outlined,
                          label: _priority == TaskPriority.medium
                              ? 'Priority'
                              : _priority.label,
                          selected: _priority != TaskPriority.medium,
                          onTap: _pickPriority,
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          icon: Icons.book_outlined,
                          label: subjectName ?? 'Subject',
                          selected: subjectName != null,
                          onTap: () => _pickSingleGroup(
                            OrganizationKind.subject,
                            subjects,
                            _subjectId,
                            (id) => setState(() => _subjectId = id),
                          ),
                          onClear: subjectName == null
                              ? null
                              : () => setState(() => _subjectId = null),
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          icon: _reminderMinutesBefore == reminderMutedSentinel
                              ? Icons.notifications_off_outlined
                              : Icons.notifications_none_outlined,
                          label: _reminderMinutesBefore == null
                              ? 'Reminder'
                              : _reminderMinutesBefore == reminderMutedSentinel
                              ? 'Reminder: Off'
                              : formatReminderOffset(_reminderMinutesBefore),
                          selected: _reminderMinutesBefore != null,
                          onTap: _pickReminder,
                          onClear: _reminderMinutesBefore == null
                              ? null
                              : () => setState(
                                  () => _reminderMinutesBefore = null,
                                ),
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          icon: Icons.folder_outlined,
                          label: folderName ?? 'Folder',
                          selected: folderName != null,
                          onTap: () => _pickSingleGroup(
                            OrganizationKind.folder,
                            folders,
                            _folderId,
                            (id) => setState(() => _folderId = id),
                          ),
                          onClear: folderName == null
                              ? null
                              : () => setState(() => _folderId = null),
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          icon: Icons.sell_outlined,
                          label: _labelIds.isEmpty
                              ? 'Tags'
                              : '${_labelIds.length} ${_labelIds.length == 1 ? 'tag' : 'tags'}',
                          selected: _labelIds.isNotEmpty,
                          onTap: () => _pickTags(tags),
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          icon: Icons.repeat,
                          label: _repeat?.label ?? 'Repeat',
                          selected: _repeat != null,
                          onTap: _pickRepeat,
                          onClear: _repeat == null
                              ? null
                              : () => setState(() => _repeat = null),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TaskspaceCard(
                    padding: EdgeInsets.zero,
                    radius: 14,
                    backgroundColor: tokens.subtleSurface,
                    borderColor: Colors.transparent,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () =>
                              setState(() => _showDetails = !_showDetails),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.notes_rounded,
                                  size: 18,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Details',
                                        style: theme.textTheme.labelLarge,
                                      ),
                                      if (!_showDetails &&
                                          _notesController.text
                                              .trim()
                                              .isNotEmpty)
                                        Text(
                                          _notesController.text.trim(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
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
                                Icon(
                                  _showDetails
                                      ? Icons.keyboard_arrow_up
                                      : Icons.keyboard_arrow_down,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_showDetails)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                            child: TextField(
                              key: const ValueKey('quick-task-notes'),
                              controller: _notesController,
                              minLines: 2,
                              maxLines: 4,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: InputDecoration(
                                hintText: 'Add notes',
                                fillColor: tokens.card,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const ValueKey('quick-task-submit'),
                    onPressed: _saving ? null : _submit,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add),
                    label: Text(_saving ? 'Saving…' : 'Add task'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReminderChoice {
  const _ReminderChoice(this.minutesBefore);

  final int? minutesBefore;

  @override
  bool operator ==(Object other) =>
      other is _ReminderChoice && other.minutesBefore == minutesBefore;

  @override
  int get hashCode => minutesBefore.hashCode;
}

class _PickerOption<T> {
  const _PickerOption({required this.value, required this.label, this.leading});

  final T value;
  final String label;
  final Widget? leading;
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.onClear,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;

    return InputChip(
      avatar: Icon(icon, size: 16, color: fg),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
      onDeleted: onClear,
      deleteIcon: onClear == null
          ? null
          : Icon(Icons.close, size: 16, color: fg),
      deleteButtonTooltipMessage: onClear == null ? null : 'Clear $label',
    );
  }
}
