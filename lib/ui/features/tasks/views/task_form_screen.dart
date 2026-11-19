import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../view_models/task_providers.dart';
import 'task_format.dart';

class TaskFormScreen extends ConsumerStatefulWidget {
  const TaskFormScreen({this.task, super.key});

  final PlannerTask? task;

  @override
  ConsumerState<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends ConsumerState<TaskFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _notes;
  TaskPriority _priority = TaskPriority.medium;
  DateTime? _dueAt;
  bool _saveAttempted = false;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.task?.title ?? '');
    _notes = TextEditingController(text: widget.task?.notes ?? '');
    _priority = widget.task?.priority ?? TaskPriority.medium;
    _dueAt = widget.task?.dueAt;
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

  Future<void> _save() async {
    if (ref.read(taskActionsProvider).isLoading) return;
    if (!_formKey.currentState!.validate()) return;
    _saveAttempted = true;
    final draft = TaskDraft(
      title: _title.text,
      notes: _notes.text,
      dueAt: _dueAt,
      priority: _priority,
    );
    final actions = ref.read(taskActionsProvider.notifier);
    int? id;
    if (widget.task == null) {
      id = await actions.createTask(draft);
    } else {
      final saved = await actions.updateTask(widget.task!.id, draft);
      if (saved) id = widget.task!.id;
    }
    if (mounted && id != null) context.go('/tasks/$id');
  }

  @override
  Widget build(BuildContext context) {
    final saveState = ref.watch(taskActionsProvider);
    final saving = saveState.isLoading;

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
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    TextFormField(
                      controller: _title,
                      enabled: !saving,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        hintText: 'What do you need to do?',
                        border: OutlineInputBorder(),
                      ),
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      validator: TaskDraft.validateTitle,
                    ),
                    const SizedBox(height: 24),
                    DropdownButtonFormField<TaskPriority>(
                      initialValue: _priority,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Priority',
                        border: OutlineInputBorder(),
                      ),
                      items: TaskPriority.values
                          .map(
                            (priority) => DropdownMenuItem(
                              value: priority,
                              child: Text(priority.label),
                            ),
                          )
                          .toList(),
                      onChanged: saving
                          ? null
                          : (value) => setState(() => _priority = value!),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Deadline',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(formatDeadline(context, _dueAt)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: saving ? null : _pickDate,
                          icon: const Icon(Icons.calendar_today_outlined),
                          label: Text(
                            _dueAt == null ? 'Add date' : 'Change date',
                          ),
                        ),
                        if (_dueAt != null) ...[
                          OutlinedButton.icon(
                            onPressed: saving ? null : _pickTime,
                            icon: const Icon(Icons.schedule),
                            label: const Text('Change time'),
                          ),
                          TextButton(
                            onPressed: saving
                                ? null
                                : () => setState(() => _dueAt = null),
                            child: const Text('Remove deadline'),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _notes,
                      enabled: !saving,
                      minLines: 4,
                      maxLines: 8,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Notes',
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (_saveAttempted && saveState.hasError) ...[
                      Text(
                        'Could not save the task. Try again.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    FilledButton.icon(
                      onPressed: saving ? null : _save,
                      icon: saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check),
                      label: Text(
                        saving
                            ? 'Saving…'
                            : widget.task == null
                            ? 'Create task'
                            : 'Save changes',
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
