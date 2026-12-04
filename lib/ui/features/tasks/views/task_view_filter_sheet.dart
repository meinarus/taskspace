import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/task_organization.dart';
import '../../../core/widgets/surface_widgets.dart';

enum TaskGroupBy {
  folder('Folder'),
  none('None'),
  date('Date'),
  priority('Priority'),
  subject('Subject'),
  tag('Tag');

  const TaskGroupBy(this.label);
  final String label;
}

enum TaskSortBy {
  date('Date'),
  priority('Priority'),
  title('Title');

  const TaskSortBy(this.label);
  final String label;
}

enum TaskDateFilter {
  all('All'),
  overdue('Overdue'),
  today('Today'),
  upcoming('Upcoming'),
  noDate('No date');

  const TaskDateFilter(this.label);
  final String label;
}

class TaskViewOptions {
  const TaskViewOptions({
    this.groupBy = TaskGroupBy.folder,
    this.sortBy = TaskSortBy.date,
    this.ascending = true,
    this.subjectId,
    this.folderId,
    this.inboxOnly = false,
    this.dateFilter = TaskDateFilter.all,
    this.priority,
    this.tagId,
  });

  static const defaults = TaskViewOptions();

  final TaskGroupBy groupBy;
  final TaskSortBy sortBy;
  final bool ascending;
  final int? subjectId;
  final int? folderId;
  final bool inboxOnly;
  final TaskDateFilter dateFilter;
  final TaskPriority? priority;
  final int? tagId;

  int get activeFilterCount => [
    subjectId != null,
    folderId != null || inboxOnly,
    dateFilter != TaskDateFilter.all,
    priority != null,
    tagId != null,
  ].where((active) => active).length;

  bool get hasCustomView =>
      groupBy != defaults.groupBy ||
      sortBy != defaults.sortBy ||
      ascending != defaults.ascending ||
      activeFilterCount > 0;

  TaskViewOptions copyWith({
    TaskGroupBy? groupBy,
    TaskSortBy? sortBy,
    bool? ascending,
    int? subjectId,
    bool clearSubject = false,
    int? folderId,
    bool clearFolder = false,
    bool? inboxOnly,
    TaskDateFilter? dateFilter,
    TaskPriority? priority,
    bool clearPriority = false,
    int? tagId,
    bool clearTag = false,
  }) => TaskViewOptions(
    groupBy: groupBy ?? this.groupBy,
    sortBy: sortBy ?? this.sortBy,
    ascending: ascending ?? this.ascending,
    subjectId: clearSubject ? null : (subjectId ?? this.subjectId),
    folderId: clearFolder ? null : (folderId ?? this.folderId),
    inboxOnly: inboxOnly ?? this.inboxOnly,
    dateFilter: dateFilter ?? this.dateFilter,
    priority: clearPriority ? null : (priority ?? this.priority),
    tagId: clearTag ? null : (tagId ?? this.tagId),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TaskViewOptions &&
          groupBy == other.groupBy &&
          sortBy == other.sortBy &&
          ascending == other.ascending &&
          subjectId == other.subjectId &&
          folderId == other.folderId &&
          inboxOnly == other.inboxOnly &&
          dateFilter == other.dateFilter &&
          priority == other.priority &&
          tagId == other.tagId;

  @override
  int get hashCode => Object.hash(
    groupBy,
    sortBy,
    ascending,
    subjectId,
    folderId,
    inboxOnly,
    dateFilter,
    priority,
    tagId,
  );
}

Future<TaskViewOptions?> showTaskViewFilterSheet(
  BuildContext context, {
  required TaskViewOptions initial,
  required OrganizationCatalog catalog,
}) {
  return showModalBottomSheet<TaskViewOptions>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) =>
        _TaskViewFilterSheet(initial: initial, catalog: catalog),
  );
}

class _TaskViewFilterSheet extends StatefulWidget {
  const _TaskViewFilterSheet({required this.initial, required this.catalog});

  final TaskViewOptions initial;
  final OrganizationCatalog catalog;

  @override
  State<_TaskViewFilterSheet> createState() => _TaskViewFilterSheetState();
}

class _TaskViewFilterSheetState extends State<_TaskViewFilterSheet> {
  late TaskViewOptions _options;

  @override
  void initState() {
    super.initState();
    _options = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subjects = widget.catalog.ofKind(OrganizationKind.subject);
    final folders = widget.catalog.ofKind(OrganizationKind.folder);
    final tags = widget.catalog.ofKind(OrganizationKind.label);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      builder: (context, scrollController) => Column(
        children: [
          const BottomSheetHeader(title: 'View & filter'),
          Expanded(
            child: ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              children: [
                _SectionLabel('Group by', theme),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final mode in TaskGroupBy.values)
                      ChoiceChip(
                        showCheckmark: false,
                        label: Text(mode.label),
                        selected: _options.groupBy == mode,
                        onSelected: (_) => setState(
                          () => _options = _options.copyWith(groupBy: mode),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                _SectionLabel('Sort by', theme),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final sort in TaskSortBy.values)
                      ChoiceChip(
                        showCheckmark: false,
                        label: Text(sort.label),
                        selected: _options.sortBy == sort,
                        onSelected: (_) => setState(
                          () => _options = _options.copyWith(sortBy: sort),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                _SectionLabel('Direction', theme),
                TaskspaceSegmentedControl<bool>(
                  options: const [
                    SegmentOption(
                      value: true,
                      label: 'Ascending',
                      icon: Icons.arrow_upward_rounded,
                    ),
                    SegmentOption(
                      value: false,
                      label: 'Descending',
                      icon: Icons.arrow_downward_rounded,
                    ),
                  ],
                  selected: _options.ascending,
                  onChanged: (asc) => setState(
                    () => _options = _options.copyWith(ascending: asc),
                  ),
                ),
                const SizedBox(height: 22),
                const Divider(),
                const SizedBox(height: 16),
                Text('Filters', style: theme.textTheme.titleMedium),
                if (subjects.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _SubLabel('Subject', theme),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        showCheckmark: false,
                        label: const Text('All'),
                        selected: _options.subjectId == null,
                        onSelected: (_) => setState(
                          () =>
                              _options = _options.copyWith(clearSubject: true),
                        ),
                      ),
                      for (final subject in subjects)
                        ChoiceChip(
                          showCheckmark: false,
                          label: Text(subject.name),
                          selected: _options.subjectId == subject.id,
                          onSelected: (_) => setState(
                            () => _options = _options.copyWith(
                              subjectId: subject.id,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                _SubLabel('Folder', theme),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      showCheckmark: false,
                      label: const Text('All'),
                      selected:
                          !_options.inboxOnly && _options.folderId == null,
                      onSelected: (_) => setState(
                        () => _options = _options.copyWith(
                          clearFolder: true,
                          inboxOnly: false,
                        ),
                      ),
                    ),
                    ChoiceChip(
                      showCheckmark: false,
                      label: const Text('Inbox'),
                      selected: _options.inboxOnly,
                      onSelected: (_) => setState(
                        () => _options = _options.copyWith(
                          clearFolder: true,
                          inboxOnly: true,
                        ),
                      ),
                    ),
                    for (final folder in folders)
                      ChoiceChip(
                        showCheckmark: false,
                        label: Text(folder.name),
                        selected:
                            !_options.inboxOnly &&
                            _options.folderId == folder.id,
                        onSelected: (_) => setState(
                          () => _options = _options.copyWith(
                            folderId: folder.id,
                            inboxOnly: false,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                _SubLabel('Date', theme),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final dateFilter in TaskDateFilter.values)
                      ChoiceChip(
                        showCheckmark: false,
                        label: Text(dateFilter.label),
                        selected: _options.dateFilter == dateFilter,
                        onSelected: (_) => setState(
                          () => _options = _options.copyWith(
                            dateFilter: dateFilter,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                _SubLabel('Priority', theme),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      showCheckmark: false,
                      label: const Text('All'),
                      selected: _options.priority == null,
                      onSelected: (_) => setState(
                        () => _options = _options.copyWith(clearPriority: true),
                      ),
                    ),
                    for (final priority in TaskPriority.values.reversed)
                      ChoiceChip(
                        showCheckmark: false,
                        label: Text(priority.label),
                        selected: _options.priority == priority,
                        onSelected: (_) => setState(
                          () =>
                              _options = _options.copyWith(priority: priority),
                        ),
                      ),
                  ],
                ),
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _SubLabel('Tags', theme),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        showCheckmark: false,
                        label: const Text('All'),
                        selected: _options.tagId == null,
                        onSelected: (_) => setState(
                          () => _options = _options.copyWith(clearTag: true),
                        ),
                      ),
                      for (final tag in tags)
                        ChoiceChip(
                          showCheckmark: false,
                          label: Text(tag.name),
                          selected: _options.tagId == tag.id,
                          onSelected: (_) => setState(
                            () => _options = _options.copyWith(tagId: tag.id),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () =>
                        setState(() => _options = TaskViewOptions.defaults),
                    child: const Text('Reset'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, _options),
                    child: const Text('Done'),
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, this.theme);

  final String text;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _SubLabel extends StatelessWidget {
  const _SubLabel(this.text, this.theme);

  final String text;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
