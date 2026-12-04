import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/tab_intents.dart';
import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/task_organization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../../home/view_models/home_overview_providers.dart';
import '../../organization/view_models/organization_providers.dart';
import '../view_models/task_providers.dart';
import 'task_list_tile.dart';
import 'task_quick_add_sheet.dart';
import 'task_view_filter_sheet.dart';

class TaskListScreen extends ConsumerStatefulWidget {
  const TaskListScreen({this.group, super.key});

  final OrganizationItem? group;

  @override
  ConsumerState<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends ConsumerState<TaskListScreen> {
  final _search = TextEditingController();
  String _query = '';
  TasksQuickFilter _quickFilter = TasksQuickFilter.all;
  TaskViewOptions _options = TaskViewOptions.defaults;
  final Set<String> _collapsedGroups = {};
  DateTime? _intentReferenceNow;

  @override
  void initState() {
    super.initState();
    if (widget.group != null) {
      _options = _options.copyWith(groupBy: TaskGroupBy.none);
    }
    Future.microtask(_consumeFilterIntent);
  }

  void _consumeFilterIntent() {
    if (!mounted || widget.group != null) return;
    final intent = ref.read(tasksFilterIntentProvider);
    if (intent == null) return;
    ref.read(tasksFilterIntentProvider.notifier).clear();
    _applyIntent(intent);
  }

  void _applyIntent(TasksTabIntent intent) {
    _search.clear();
    setState(() {
      _query = '';
      _intentReferenceNow = intent.referenceNow;
      _collapsedGroups.clear();
      final preserved = TaskViewOptions(
        groupBy: _options.groupBy,
        sortBy: _options.sortBy,
        ascending: _options.ascending,
      );
      switch (intent.filter) {
        case TasksQuickFilter.all:
          _quickFilter = TasksQuickFilter.all;
          _options = preserved;
        case TasksQuickFilter.highPriority:
          _quickFilter = TasksQuickFilter.highPriority;
          _options = preserved;
        case TasksQuickFilter.dueSoon:
          _quickFilter = TasksQuickFilter.dueSoon;
          _options = preserved;
        case TasksQuickFilter.completed:
          _quickFilter = TasksQuickFilter.completed;
          _options = preserved;
        case TasksQuickFilter.today:
          _quickFilter = TasksQuickFilter.all;
          _options = preserved.copyWith(dateFilter: TaskDateFilter.today);
        case TasksQuickFilter.overdue:
          _quickFilter = TasksQuickFilter.all;
          _options = preserved.copyWith(dateFilter: TaskDateFilter.overdue);
        case TasksQuickFilter.upcoming:
          _quickFilter = TasksQuickFilter.all;
          _options = preserved.copyWith(dateFilter: TaskDateFilter.upcoming);
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clearAllFilters() {
    _search.clear();
    setState(() {
      _query = '';
      _intentReferenceNow = null;
      _quickFilter = TasksQuickFilter.all;
      _options = TaskViewOptions(
        groupBy: _options.groupBy,
        sortBy: _options.sortBy,
        ascending: _options.ascending,
      );
    });
  }

  TaskViewOptions _pruneOptionsForCatalog(
    TaskViewOptions options,
    OrganizationCatalog catalog,
  ) {
    final clearSubject =
        options.subjectId != null &&
        catalog.nameOf(OrganizationKind.subject, options.subjectId) == null;
    final clearFolder =
        options.folderId != null &&
        catalog.nameOf(OrganizationKind.folder, options.folderId) == null;
    final clearTag =
        options.tagId != null &&
        catalog.nameOf(OrganizationKind.label, options.tagId) == null;
    if (!clearSubject && !clearFolder && !clearTag) return options;
    return options.copyWith(
      clearSubject: clearSubject,
      clearFolder: clearFolder,
      clearTag: clearTag,
    );
  }

  void _selectQuickFilter(TasksQuickFilter next) {
    HapticFeedback.selectionClick();
    setState(() {
      _intentReferenceNow = null;
      _quickFilter = next;
      switch (next) {
        case TasksQuickFilter.all:
          _options = _options.copyWith(
            dateFilter: TaskDateFilter.all,
            clearPriority: true,
          );
        case TasksQuickFilter.highPriority:
          _options = _options.copyWith(clearPriority: true);
        case TasksQuickFilter.dueSoon:
        case TasksQuickFilter.completed:
          _options = _options.copyWith(dateFilter: TaskDateFilter.all);
        case TasksQuickFilter.today:
        case TasksQuickFilter.overdue:
        case TasksQuickFilter.upcoming:
          break;
      }
    });
  }

  Future<void> _openViewFilterSheet(OrganizationCatalog catalog) async {
    FocusScope.of(context).unfocus();
    final updated = await showTaskViewFilterSheet(
      context,
      initial: _options,
      catalog: catalog,
    );
    if (updated != null && mounted) {
      final latestCatalog = ref.read(organizationCatalogProvider).asData?.value;
      final validated = latestCatalog == null
          ? updated
          : _pruneOptionsForCatalog(updated, latestCatalog);
      setState(() {
        _intentReferenceNow = null;
        _options = validated;
        if (validated.dateFilter != TaskDateFilter.all &&
            (_quickFilter == TasksQuickFilter.dueSoon ||
                _quickFilter == TasksQuickFilter.completed)) {
          _quickFilter = TasksQuickFilter.all;
        }
        if (validated.priority != null &&
            _quickFilter == TasksQuickFilter.highPriority) {
          _quickFilter = TasksQuickFilter.all;
        }
      });
    }
  }

  List<PlannerTask> _filterAndSort(
    List<PlannerTask> source,
    OrganizationCatalog catalog,
    DateTime now,
  ) {
    final trimmedQuery = _query.trim().toLowerCase();
    final dueSoonEndExclusive = DateTime(now.year, now.month, now.day + 3);

    final filtered = source.where((task) {
      // Quick filter strip
      switch (_quickFilter) {
        case TasksQuickFilter.completed:
          if (!task.isCompleted) return false;
        case TasksQuickFilter.highPriority:
          if (task.isCompleted || task.priority != TaskPriority.high) {
            return false;
          }
        case TasksQuickFilter.dueSoon:
          if (task.isCompleted ||
              task.dueAt == null ||
              !task.dueAt!.isBefore(dueSoonEndExclusive)) {
            return false;
          }
        case TasksQuickFilter.all:
        case TasksQuickFilter.today:
        case TasksQuickFilter.overdue:
        case TasksQuickFilter.upcoming:
          if (task.isCompleted) return false;
      }

      // Search across title, notes, and subject name
      if (trimmedQuery.isNotEmpty) {
        final subjectName =
            catalog
                .nameOf(OrganizationKind.subject, task.subjectId)
                ?.toLowerCase() ??
            '';
        final matches =
            task.title.toLowerCase().contains(trimmedQuery) ||
            task.notes.toLowerCase().contains(trimmedQuery) ||
            subjectName.contains(trimmedQuery);
        if (!matches) return false;
      }

      // Detailed filters
      if (_options.subjectId != null && task.subjectId != _options.subjectId) {
        return false;
      }
      if (_options.inboxOnly && task.folderId != null) return false;
      if (!_options.inboxOnly &&
          _options.folderId != null &&
          task.folderId != _options.folderId) {
        return false;
      }
      if (_options.priority != null && task.priority != _options.priority) {
        return false;
      }
      if (_options.tagId != null && !task.labelIds.contains(_options.tagId)) {
        return false;
      }
      switch (_options.dateFilter) {
        case TaskDateFilter.all:
          break;
        case TaskDateFilter.overdue:
          if (!isTaskOverdue(task, now)) return false;
        case TaskDateFilter.today:
          if (!isTaskDueTodayRemaining(task, now)) return false;
        case TaskDateFilter.upcoming:
          if (!isTaskFutureUpcoming(task, now)) return false;
        case TaskDateFilter.noDate:
          if (task.dueAt != null) return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      int result;
      switch (_options.sortBy) {
        case TaskSortBy.title:
          result = a.title.toLowerCase().compareTo(b.title.toLowerCase());
        case TaskSortBy.priority:
          result = b.priority.index.compareTo(a.priority.index);
          if (result == 0) {
            result = _compareNullableDate(a.dueAt, b.dueAt);
          }
        case TaskSortBy.date:
          result = _compareNullableDate(a.dueAt, b.dueAt);
          if (result == 0) {
            result = b.priority.index.compareTo(a.priority.index);
          }
      }
      if (result == 0) result = a.id.compareTo(b.id);
      return _options.ascending ? result : -result;
    });

    return filtered;
  }

  static int _compareNullableDate(DateTime? a, DateTime? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return a.compareTo(b);
  }

  List<_TaskSection> _buildSections(
    List<PlannerTask> items,
    OrganizationCatalog catalog,
    DateTime now,
  ) {
    if (_options.groupBy == TaskGroupBy.none) {
      return [
        _TaskSection(
          key: 'all',
          title: '',
          icon: null,
          tasks: items,
          showHeader: false,
        ),
      ];
    }

    final buckets = <String, _TaskSection>{};
    void addToBucket(
      String key,
      String title,
      IconData icon,
      PlannerTask task,
    ) {
      final existing = buckets[key];
      if (existing != null) {
        existing.tasks.add(task);
      } else {
        buckets[key] = _TaskSection(
          key: key,
          title: title,
          icon: icon,
          tasks: [task],
        );
      }
    }

    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);

    for (final task in items) {
      switch (_options.groupBy) {
        case TaskGroupBy.folder:
          final folderName = catalog.nameOf(
            OrganizationKind.folder,
            task.folderId,
          );
          if (folderName == null) {
            addToBucket('inbox', 'Inbox', Icons.inbox_outlined, task);
          } else {
            addToBucket(
              'folder-${task.folderId}',
              folderName,
              Icons.folder_outlined,
              task,
            );
          }
        case TaskGroupBy.subject:
          final subjectName = catalog.nameOf(
            OrganizationKind.subject,
            task.subjectId,
          );
          if (subjectName == null) {
            addToBucket('no-subject', 'No subject', Icons.book_outlined, task);
          } else {
            addToBucket(
              'subject-${task.subjectId}',
              subjectName,
              Icons.book_outlined,
              task,
            );
          }
        case TaskGroupBy.priority:
          addToBucket(
            'priority-${task.priority.name}',
            '${task.priority.label} priority',
            Icons.flag_outlined,
            task,
          );
        case TaskGroupBy.tag:
          if (task.labelIds.isEmpty) {
            addToBucket('no-tag', 'Untagged', Icons.sell_outlined, task);
          } else {
            final firstId = task.labelIds.first;
            final tagName =
                catalog.nameOf(OrganizationKind.label, firstId) ?? 'Untagged';
            addToBucket('tag-$firstId', tagName, Icons.sell_outlined, task);
          }
        case TaskGroupBy.date:
          final due = task.dueAt;
          if (due == null) {
            addToBucket(
              'date-none',
              'No deadline',
              Icons.event_note_outlined,
              task,
            );
          } else if (!task.isCompleted && due.isBefore(now)) {
            addToBucket(
              'date-overdue',
              'Overdue',
              Icons.warning_amber_rounded,
              task,
            );
          } else if (due.year == today.year &&
              due.month == today.month &&
              due.day == today.day) {
            addToBucket('date-today', 'Today', Icons.today_outlined, task);
          } else if (due.year == tomorrow.year &&
              due.month == tomorrow.month &&
              due.day == tomorrow.day) {
            addToBucket(
              'date-tomorrow',
              'Tomorrow',
              Icons.event_outlined,
              task,
            );
          } else {
            addToBucket(
              'date-later',
              'Later',
              Icons.calendar_month_outlined,
              task,
            );
          }
        case TaskGroupBy.none:
          break;
      }
    }

    final list = buckets.values.toList();
    if (_options.groupBy == TaskGroupBy.folder) {
      list.sort((a, b) {
        if (a.key == 'inbox') return -1;
        if (b.key == 'inbox') return 1;
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    } else if (_options.groupBy == TaskGroupBy.priority) {
      const order = {
        'priority-high': 0,
        'priority-medium': 1,
        'priority-low': 2,
      };
      list.sort((a, b) => (order[a.key] ?? 9).compareTo(order[b.key] ?? 9));
    } else if (_options.groupBy == TaskGroupBy.date) {
      const order = {
        'date-overdue': 0,
        'date-today': 1,
        'date-tomorrow': 2,
        'date-later': 3,
        'date-none': 4,
      };
      list.sort((a, b) => (order[a.key] ?? 9).compareTo(order[b.key] ?? 9));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.group == null) {
      ref.listen(tasksFilterIntentProvider, (_, next) {
        if (next != null) {
          ref.read(tasksFilterIntentProvider.notifier).clear();
          _applyIntent(next);
        }
      });
    }
    ref.listen(organizationCatalogProvider, (_, next) {
      final loaded = next.asData?.value;
      if (loaded == null) return;
      final pruned = _pruneOptionsForCatalog(_options, loaded);
      if (pruned != _options) {
        setState(() => _options = pruned);
      }
    });

    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final now = _intentReferenceNow ?? ref.watch(homeClockProvider)();
    final group = widget.group;
    final catalog =
        ref.watch(organizationCatalogProvider).asData?.value ??
        const OrganizationCatalog();
    final tasksAsync = group == null
        ? ref.watch(tasksProvider)
        : ref.watch(organizedTasksProvider((group.kind, group.id)));

    final filterCount = _options.activeFilterCount;
    final hasAnyCriteria =
        _query.trim().isNotEmpty ||
        filterCount > 0 ||
        _quickFilter != TasksQuickFilter.all;

    return Scaffold(
      appBar: AppBar(
        title: Text(group?.name ?? 'Tasks'),
        actions: [
          if (group == null)
            IconButton(
              tooltip: 'Organize',
              onPressed: () => context.push('/organization'),
              icon: const Icon(Icons.folder_copy_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('task-search-field'),
                          controller: _search,
                          textInputAction: TextInputAction.search,
                          onChanged: (value) => setState(() => _query = value),
                          decoration: InputDecoration(
                            hintText: 'Search tasks',
                            prefixIcon: const Icon(Icons.search, size: 20),
                            suffixIcon: _query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear search',
                                    icon: const Icon(Icons.close, size: 18),
                                    onPressed: () {
                                      _search.clear();
                                      setState(() => _query = '');
                                    },
                                  ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(999),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(999),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(999),
                              borderSide: BorderSide(
                                color: theme.colorScheme.primary,
                                width: 1.5,
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 11,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Badge(
                        isLabelVisible: filterCount > 0,
                        label: Text('$filterCount'),
                        child: IconButton.filledTonal(
                          tooltip: 'View and filter',
                          style: IconButton.styleFrom(
                            backgroundColor: filterCount > 0
                                ? theme.colorScheme.primaryContainer
                                : tokens.subtleSurface,
                            foregroundColor: filterCount > 0
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface,
                          ),
                          onPressed: () => _openViewFilterSheet(catalog),
                          icon: const Icon(Icons.tune_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      ChoiceChip(
                        showCheckmark: false,
                        label: const Text('All'),
                        selected:
                            _quickFilter == TasksQuickFilter.all &&
                            _options.dateFilter == TaskDateFilter.all &&
                            _options.priority == null,
                        onSelected: (_) =>
                            _selectQuickFilter(TasksQuickFilter.all),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        showCheckmark: false,
                        label: const Text('High Priority'),
                        selected: _quickFilter == TasksQuickFilter.highPriority,
                        onSelected: (_) =>
                            _selectQuickFilter(TasksQuickFilter.highPriority),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        showCheckmark: false,
                        label: const Text('Due Soon'),
                        selected: _quickFilter == TasksQuickFilter.dueSoon,
                        onSelected: (_) =>
                            _selectQuickFilter(TasksQuickFilter.dueSoon),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        showCheckmark: false,
                        label: const Text('Completed'),
                        selected: _quickFilter == TasksQuickFilter.completed,
                        onSelected: (_) =>
                            _selectQuickFilter(TasksQuickFilter.completed),
                      ),
                    ],
                  ),
                ),
                if (filterCount > 0) ...[
                  const SizedBox(height: 8),
                  _ActiveFilterChipsRow(
                    options: _options,
                    catalog: catalog,
                    onRemoveDate: () => setState(() {
                      _intentReferenceNow = null;
                      _options = _options.copyWith(
                        dateFilter: TaskDateFilter.all,
                      );
                    }),
                    onRemoveSubject: () => setState(
                      () => _options = _options.copyWith(clearSubject: true),
                    ),
                    onRemoveFolder: () => setState(
                      () => _options = _options.copyWith(
                        clearFolder: true,
                        inboxOnly: false,
                      ),
                    ),
                    onRemovePriority: () => setState(
                      () => _options = _options.copyWith(clearPriority: true),
                    ),
                    onRemoveTag: () => setState(
                      () => _options = _options.copyWith(clearTag: true),
                    ),
                    onReset: _clearAllFilters,
                  ),
                ],
                const SizedBox(height: 8),
                Expanded(
                  child: tasksAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, stackTrace) => Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: TaskspaceEmptyCard(
                          icon: Icons.error_outline,
                          title: 'Could not load tasks',
                          subtitle: 'Try refreshing your local task list.',
                          action: OutlinedButton(
                            onPressed: () => ref.invalidate(tasksProvider),
                            child: const Text('Try again'),
                          ),
                        ),
                      ),
                    ),
                    data: (allTasks) {
                      if (allTasks.isEmpty) {
                        return Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            child: TaskspaceEmptyCard(
                              icon: Icons.check_circle_outline_rounded,
                              title: 'No tasks yet',
                              subtitle: 'Tap Add task to get started.',
                              action: FilledButton.icon(
                                onPressed: () => showQuickAddTaskSheet(
                                  context,
                                  initialGroup: group,
                                ),
                                icon: const Icon(Icons.add),
                                label: const Text('Add task'),
                              ),
                            ),
                          ),
                        );
                      }

                      final visible = _filterAndSort(allTasks, catalog, now);
                      if (visible.isEmpty) {
                        return Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            child: TaskspaceEmptyCard(
                              icon: Icons.filter_list_off_rounded,
                              title: _quickFilter == TasksQuickFilter.completed
                                  ? 'No completed tasks'
                                  : 'No matching tasks',
                              subtitle: hasAnyCriteria
                                  ? 'Try adjusting your search or filters.'
                                  : 'Everything is done here.',
                              action: hasAnyCriteria
                                  ? OutlinedButton(
                                      onPressed: _clearAllFilters,
                                      child: const Text('Clear filters'),
                                    )
                                  : null,
                            ),
                          ),
                        );
                      }

                      final sections = _buildSections(visible, catalog, now);
                      return ListView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        children: [
                          for (final section in sections) ...[
                            if (section.showHeader)
                              _CollapsibleHeader(
                                title: section.title,
                                count: section.tasks.length,
                                icon: section.icon!,
                                collapsed: _collapsedGroups.contains(
                                  section.key,
                                ),
                                onTap: () => setState(() {
                                  if (!_collapsedGroups.remove(section.key)) {
                                    _collapsedGroups.add(section.key);
                                  }
                                }),
                              ),
                            if (!_collapsedGroups.contains(section.key)) ...[
                              for (final task in section.tasks) ...[
                                TaskListTile(task: task, now: now),
                                const SizedBox(height: 10),
                              ],
                            ],
                            if (section.showHeader) const SizedBox(height: 6),
                          ],
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'tasks-add-fab',
        onPressed: () => showQuickAddTaskSheet(context, initialGroup: group),
        icon: const Icon(Icons.add),
        label: const Text('Add task'),
      ),
    );
  }
}

class _ActiveFilterChipsRow extends StatelessWidget {
  const _ActiveFilterChipsRow({
    required this.options,
    required this.catalog,
    required this.onRemoveDate,
    required this.onRemoveSubject,
    required this.onRemoveFolder,
    required this.onRemovePriority,
    required this.onRemoveTag,
    required this.onReset,
  });

  final TaskViewOptions options;
  final OrganizationCatalog catalog;
  final VoidCallback onRemoveDate;
  final VoidCallback onRemoveSubject;
  final VoidCallback onRemoveFolder;
  final VoidCallback onRemovePriority;
  final VoidCallback onRemoveTag;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];
    if (options.dateFilter != TaskDateFilter.all) {
      chips.add(
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text(options.dateFilter.label),
          onDeleted: onRemoveDate,
          deleteButtonTooltipMessage:
              'Remove ${options.dateFilter.label} filter',
        ),
      );
    }
    if (options.subjectId != null) {
      final name =
          catalog.nameOf(OrganizationKind.subject, options.subjectId) ??
          'Subject';
      chips.add(
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text(name),
          onDeleted: onRemoveSubject,
          deleteButtonTooltipMessage: 'Remove $name filter',
        ),
      );
    }
    if (options.inboxOnly || options.folderId != null) {
      final label = options.inboxOnly
          ? 'Inbox'
          : (catalog.nameOf(OrganizationKind.folder, options.folderId) ??
                'Folder');
      chips.add(
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text(label),
          onDeleted: onRemoveFolder,
          deleteButtonTooltipMessage: 'Remove $label filter',
        ),
      );
    }
    if (options.priority != null) {
      chips.add(
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text(options.priority!.label),
          onDeleted: onRemovePriority,
          deleteButtonTooltipMessage:
              'Remove ${options.priority!.label} priority filter',
        ),
      );
    }
    if (options.tagId != null) {
      final name =
          catalog.nameOf(OrganizationKind.label, options.tagId) ?? 'Tag';
      chips.add(
        InputChip(
          visualDensity: VisualDensity.compact,
          label: Text('#$name'),
          onDeleted: onRemoveTag,
          deleteButtonTooltipMessage: 'Remove $name tag filter',
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < chips.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    chips[i],
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          TextButton(
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: onReset,
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }
}

class _TaskSection {
  _TaskSection({
    required this.key,
    required this.title,
    required this.icon,
    required this.tasks,
    this.showHeader = true,
  });

  final String key;
  final String title;
  final IconData? icon;
  final List<PlannerTask> tasks;
  final bool showHeader;
}

class _CollapsibleHeader extends StatelessWidget {
  const _CollapsibleHeader({
    required this.title,
    required this.count,
    required this.icon,
    required this.collapsed,
    required this.onTap,
  });

  final String title;
  final int count;
  final IconData icon;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.subtleSurface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$count',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              collapsed
                  ? Icons.keyboard_arrow_right
                  : Icons.keyboard_arrow_down,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
