import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/task_organization.dart';
import '../../organization/view_models/organization_providers.dart';
import '../view_models/task_providers.dart';
import 'task_filters_dialog.dart';
import 'task_list_tile.dart';

class TaskListScreen extends ConsumerStatefulWidget {
  const TaskListScreen({this.group, super.key});

  final OrganizationItem? group;

  @override
  ConsumerState<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends ConsumerState<TaskListScreen> {
  final _search = TextEditingController();
  String _query = '';
  TaskFilters _filters = noTaskFilters;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _search.clear();
    setState(() => _query = '');
  }

  void _clearCriteria() {
    _search.clear();
    setState(() {
      _query = '';
      _filters = noTaskFilters;
    });
  }

  Future<void> _chooseFilters(TaskFilters filters) async {
    FocusScope.of(context).unfocus();
    final result = await showDialog<TaskFilters>(
      context: context,
      builder: (context) => TaskFiltersDialog(initial: filters),
    );
    if (mounted && result != null) setState(() => _filters = result);
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    var filters = _filters;
    final subject = filters.subjectId;
    if (subject != null) {
      final catalog = ref.watch(organizationCatalogProvider).value;
      if (catalog != null &&
          catalog.nameOf(OrganizationKind.subject, subject) == null) {
        filters = (
          subjectId: null,
          priority: filters.priority,
          status: filters.status,
        );
      }
    }
    final filterCount = [
      filters.subjectId,
      filters.priority,
      filters.status,
    ].nonNulls.length;
    final hasCriteria = _query.isNotEmpty || filterCount > 0;
    final tasks = group == null
        ? ref.watch(tasksProvider)
        : ref.watch(organizedTasksProvider((group.kind, group.id)));
    return Scaffold(
      appBar: AppBar(
        title: Text(group?.name ?? 'Tasks'),
        actions: [
          IconButton(
            tooltip: 'Brightspace',
            icon: const Icon(Icons.school_outlined),
            onPressed: () => context.push('/brightspace'),
          ),
          IconButton(
            tooltip: 'Organize tasks',
            icon: const Icon(Icons.folder_outlined),
            onPressed: () => context.push('/organization'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                if (group == null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _search,
                              textInputAction: TextInputAction.search,
                              decoration: InputDecoration(
                                labelText: 'Search tasks',
                                border: const OutlineInputBorder(),
                                prefixIcon: const Icon(Icons.search),
                                suffixIcon: _search.text.isEmpty
                                    ? null
                                    : IconButton(
                                        tooltip: 'Clear search',
                                        onPressed: _clearSearch,
                                        icon: const Icon(Icons.clear),
                                      ),
                              ),
                              onChanged: (value) => setState(
                                () => _query = value.trim().toLowerCase(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.outlined(
                            tooltip: filterCount == 0
                                ? 'Filter tasks'
                                : 'Filter tasks ($filterCount active)',
                            onPressed: () => _chooseFilters(filters),
                            icon: Badge.count(
                              count: filterCount,
                              isLabelVisible: filterCount > 0,
                              child: const Icon(Icons.filter_list),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                tasks.when(
                  data: (tasks) {
                    final matches = hasCriteria
                        ? tasks.where((task) {
                            final matchesStatus = switch (filters.status) {
                              TaskStatusFilter.pending => !task.isCompleted,
                              TaskStatusFilter.completed => task.isCompleted,
                              null => true,
                            };
                            return task.title.toLowerCase().contains(_query) &&
                                (filters.subjectId == null ||
                                    task.subjectId == filters.subjectId) &&
                                (filters.priority == null ||
                                    task.priority == filters.priority) &&
                                matchesStatus;
                          }).toList()
                        : tasks;
                    if (matches.isEmpty) {
                      return SliverFillRemaining(
                        hasScrollBody: false,
                        child: _EmptyTasks(
                          onClear: hasCriteria ? _clearCriteria : null,
                        ),
                      );
                    }
                    return SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                      sliver: SliverList.separated(
                        itemCount: matches.length,
                        separatorBuilder: (context, index) =>
                            const Divider(height: 1),
                        itemBuilder: (context, index) => TaskListTile(
                          key: ValueKey(matches[index].id),
                          task: matches[index],
                        ),
                      ),
                    );
                  },
                  loading: () => const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, stackTrace) => SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Could not load tasks.'),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () => ref.invalidate(tasksProvider),
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/tasks/new', extra: group),
        icon: const Icon(Icons.add),
        label: const Text('New task'),
      ),
    );
  }
}

class _EmptyTasks extends StatelessWidget {
  const _EmptyTasks({this.onClear});

  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.checklist_rounded,
              size: 64,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 24),
            Text(
              onClear == null ? 'No tasks yet' : 'No matching tasks',
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            if (onClear == null)
              const Text(
                'Add a task to get started.',
                textAlign: TextAlign.center,
              )
            else
              TextButton(
                onPressed: onClear,
                child: const Text('Clear search and filters'),
              ),
          ],
        ),
      ),
    );
  }
}
