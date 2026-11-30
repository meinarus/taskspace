import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/reminder.dart';
import '../../../../domain/models/task_organization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../../organization/view_models/organization_providers.dart';
import '../view_models/task_providers.dart';

Future<int?> showQuickAddTaskSheet(
  BuildContext context, {
  DateTime? initialDueAt,
  DateTime? initialDoAt,
  OrganizationItem? initialGroup,
}) {
  return showModalBottomSheet<int?>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _QuickAddTaskSheet(
      initialDueAt: initialDueAt,
      initialDoAt: initialDoAt,
      initialGroup: initialGroup,
    ),
  );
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
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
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

  Future<void> _pickPriority() async {
    final picked = await showModalBottomSheet<TaskPriority>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BottomSheetHeader(title: 'Priority'),
            for (final priority in TaskPriority.values.reversed)
              ListTile(
                title: Text(priority.label),
                trailing: priority == _priority
                    ? Icon(
                        Icons.check,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.pop(context, priority),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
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
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BottomSheetHeader(title: 'Reminder'),
            ListTile(
              title: const Text('None'),
              trailing: _reminderMinutesBefore == null
                  ? Icon(
                      Icons.check,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () => Navigator.pop(context, -1),
            ),
            for (final minutes in taskReminderPresets)
              ListTile(
                title: Text(formatReminderOffset(minutes)),
                trailing: _reminderMinutesBefore == minutes
                    ? Icon(
                        Icons.check,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.pop(context, minutes),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _reminderMinutesBefore = picked < 0 ? null : picked);
    }
  }

  Future<void> _pickSingleGroup(
    OrganizationKind kind,
    List<OrganizationItem> items,
    int? current,
    ValueChanged<int?> onSelected,
  ) async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BottomSheetHeader(title: kind.heading),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Text(
                  'No ${kind.heading.toLowerCase()} yet. Add them in Settings → Organization.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else ...[
              ListTile(
                title: Text('No ${kind.singular}'),
                trailing: current == null
                    ? Icon(
                        Icons.check,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.pop(context, -1),
              ),
              for (final item in items)
                ListTile(
                  title: Text(item.name),
                  trailing: current == item.id
                      ? Icon(
                          Icons.check,
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : null,
                  onTap: () => Navigator.pop(context, item.id),
                ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      onSelected(picked < 0 ? null : picked);
    }
  }

  Future<void> _pickTags(List<OrganizationItem> tags) async {
    final draft = {..._labelIds};
    final saved = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BottomSheetHeader(title: 'Tags'),
              if (tags.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Text(
                    'No tags yet. Add them in Settings → Organization.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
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
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BottomSheetHeader(title: 'Repeat'),
            ListTile(
              title: const Text('Does not repeat'),
              trailing: _repeat == null
                  ? Icon(
                      Icons.check,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () => Navigator.pop(context, -1),
            ),
            for (final option in TaskRepeat.values)
              ListTile(
                title: Text(option.label),
                trailing: _repeat == option
                    ? Icon(
                        Icons.check,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.pop(context, option.index),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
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
      reminderMinutesBefore: _dueAt == null ? null : _reminderMinutesBefore,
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
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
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
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    onChanged: (_) {
                      if (_titleError != null) {
                        setState(() => _titleError = null);
                      }
                    },
                    decoration: InputDecoration(
                      labelText: 'Task',
                      hintText: 'e.g., Finish lab report',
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
                                  _reminderMinutesBefore = null;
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
                          icon: Icons.notifications_none_outlined,
                          label: _reminderMinutesBefore == null
                              ? 'Reminder'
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    radius: 14,
                    backgroundColor: tokens.subtleSurface,
                    borderColor: Colors.transparent,
                    onTap: () => setState(() => _showDetails = !_showDetails),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.notes_rounded,
                              size: 18,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Details',
                                    style: theme.textTheme.labelLarge,
                                  ),
                                  if (!_showDetails)
                                    Text(
                                      _notesController.text.trim().isEmpty
                                          ? 'Notes and description'
                                          : _notesController.text.trim(),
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
                        if (_showDetails) ...[
                          const SizedBox(height: 10),
                          TextField(
                            key: const ValueKey('quick-task-notes'),
                            controller: _notesController,
                            minLines: 2,
                            maxLines: 4,
                            decoration: InputDecoration(
                              hintText: 'Add notes or submission details',
                              fillColor: tokens.card,
                            ),
                          ),
                        ],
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
    final tokens = TaskspaceColors.of(context);
    final fg = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;

    return Material(
      color: selected ? theme.colorScheme.primaryContainer : tokens.card,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected
              ? theme.colorScheme.primary.withValues(alpha: 0.35)
              : tokens.cardBorder,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: selected
                      ? theme.colorScheme.onPrimaryContainer
                      : theme.colorScheme.onSurface,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              if (onClear != null) ...[
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: onClear,
                  child: Icon(Icons.close, size: 14, color: fg),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
