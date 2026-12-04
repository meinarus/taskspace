import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/brightspace_account.dart';
import '../../../core/theme/app_theme.dart';
import '../view_models/brightspace_providers.dart';

class BrightspaceCoursesScreen extends ConsumerStatefulWidget {
  const BrightspaceCoursesScreen({super.key});

  @override
  ConsumerState<BrightspaceCoursesScreen> createState() =>
      _BrightspaceCoursesScreenState();
}

class _BrightspaceCoursesScreenState
    extends ConsumerState<BrightspaceCoursesScreen> {
  Set<String>? _selected;
  Set<String> _initial = {};
  String _query = '';
  String _courseTab = 'all';
  bool _leaving = false;

  bool get _dirty =>
      _selected != null &&
      (_selected!.length != _initial.length ||
          !_initial.containsAll(_selected!));

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(brightspaceActionsProvider).isLoading;
    return PopScope(
      canPop: _leaving || !_dirty && !busy,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || busy) return;
        final discard = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Discard course changes?'),
            content: const Text(
              'Your previous course selection will stay saved.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep editing'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Discard'),
              ),
            ],
          ),
        );
        if (discard == true && mounted) {
          _leave();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Manage courses')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ref
                  .watch(brightspaceAccountProvider)
                  .when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, stack) => Center(
                      child: TextButton(
                        onPressed: () =>
                            ref.invalidate(brightspaceAccountProvider),
                        child: const Text('Could not load courses. Try again.'),
                      ),
                    ),
                    data: (account) => account == null
                        ? const Center(
                            child: Text(
                              'Connect Brightspace to choose courses.',
                            ),
                          )
                        : _courses(account, busy),
                  ),
            ),
          ),
        ),
      ),
    );
  }

  void _leave() {
    setState(() => _leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop();
    });
  }

  Widget _courses(BrightspaceAccount account, bool busy) {
    if (_selected == null) {
      final available = account.courses.map((course) => course.id).toSet();
      _initial = account.selectedCourseIds.intersection(available);
      _selected = {..._initial};
    }
    final semesters =
        <String, BrightspaceSemester>{
          for (final course in account.courses)
            for (final semester in course.semesters) semester.id: semester,
        }.values.toList()..sort(
          (a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()),
        );
    final tabs = <(String, String)>[
      ('all', 'All'),
      if (account.courses.any((course) => course.isPinned))
        ('pinned', 'Pinned'),
      for (final semester in semesters)
        ('semester-${semester.id}', semester.name),
    ];
    final tabIndex = tabs.indexWhere((tab) => tab.$1 == _courseTab);
    final activeTab = tabIndex < 0 ? 'all' : _courseTab;
    final courses = account.courses
        .where(
          (course) =>
              (activeTab == 'all' ||
                  activeTab == 'pinned' && course.isPinned ||
                  course.semesters.any(
                    (semester) => activeTab == 'semester-${semester.id}',
                  )) &&
              '${course.name} ${course.code}'.toLowerCase().contains(_query),
        )
        .toList();
    final shownIds = courses.map((course) => course.id).toSet();
    final allShownSelected =
        shownIds.isNotEmpty && _selected!.containsAll(shownIds);
    final anyShownSelected = shownIds.any(_selected!.contains);
    final error = ref.watch(brightspaceActionsProvider).error;
    final unavailableCount = account.selectedCourseIds
        .where((id) => !account.courses.any((course) => course.id == id))
        .length;
    final tokens = TaskspaceColors.of(context);
    final theme = Theme.of(context);

    return DefaultTabController(
      key: ValueKey(tabs.map((tab) => tab.$1).join('|')),
      length: tabs.length,
      initialIndex: tabIndex < 0 ? 0 : tabIndex,
      child: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Select courses for coursework imports. You can change these anytime.',
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Deselecting a course stops future syncing. Tasks already imported stay saved.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (account.needsReconnect) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Showing saved courses. Reconnect Brightspace to update this list.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ],
                        if (unavailableCount > 0) ...[
                          const SizedBox(height: 8),
                          Text(
                            '$unavailableCount previously selected courses are no longer in this list. Saving will remove them from your selection.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (account.semesterDetailsUnavailable) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Some semester details could not be loaded. All accessible courses are still listed in All.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        TextField(
                          key: const Key('course-search'),
                          enabled: !busy,
                          decoration: const InputDecoration(
                            labelText: 'Search courses',
                            prefixIcon: Icon(Icons.search),
                          ),
                          onChanged: (value) => setState(
                            () => _query = value.trim().toLowerCase(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    onTap: (index) =>
                        setState(() => _courseTab = tabs[index].$1),
                    tabs: [
                      for (final tab in tabs)
                        Tab(
                          key: ValueKey('course-tab-${tab.$1}'),
                          child: Tooltip(
                            message: tab.$2,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 240),
                              child: Text(
                                tab.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                SliverToBoxAdapter(
                  child: CheckboxListTile(
                    key: const Key('select-all-courses'),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('Select all'),
                    subtitle: Text(
                      '${courses.length} ${courses.length == 1 ? 'course' : 'courses'} shown',
                    ),
                    tristate: true,
                    value: allShownSelected
                        ? true
                        : anyShownSelected
                        ? null
                        : false,
                    onChanged: busy || shownIds.isEmpty
                        ? null
                        : (_) => setState(() {
                            if (allShownSelected) {
                              _selected!.removeAll(shownIds);
                            } else {
                              _selected!.addAll(shownIds);
                            }
                          }),
                  ),
                ),
                if (courses.isEmpty)
                  SliverToBoxAdapter(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          account.courses.isEmpty
                              ? 'No accessible courses were found. Refresh courses after your school enrolls you.'
                              : _query.isNotEmpty
                              ? 'No courses match your search.'
                              : 'No courses in this tab.',
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    sliver: SliverList.builder(
                      itemCount: courses.length,
                      itemBuilder: (context, index) {
                        final course = courses[index];
                        final isFirst = index == 0;
                        final isLast = index == courses.length - 1;
                        final radius = BorderRadius.vertical(
                          top: isFirst
                              ? const Radius.circular(16)
                              : Radius.zero,
                          bottom: isLast
                              ? const Radius.circular(16)
                              : Radius.zero,
                        );
                        return ClipRRect(
                          borderRadius: radius,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border(
                                top: isFirst
                                    ? BorderSide(color: tokens.cardBorder)
                                    : BorderSide.none,
                                bottom: BorderSide(color: tokens.cardBorder),
                                left: BorderSide(color: tokens.cardBorder),
                                right: BorderSide(color: tokens.cardBorder),
                              ),
                            ),
                            child: Material(
                              color: tokens.card,
                              child: CheckboxListTile(
                                key: ValueKey('course-${course.id}'),
                                title: Text(course.name),
                                subtitle: course.code.isEmpty
                                    ? null
                                    : Text(course.code),
                                value: _selected!.contains(course.id),
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                onChanged: busy
                                    ? null
                                    : (checked) => setState(() {
                                        if (checked == true) {
                                          _selected!.add(course.id);
                                        } else {
                                          _selected!.remove(course.id);
                                        }
                                      }),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) ...[
                  Text(
                    error.toString(),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '${_selected!.length} selected',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: busy
                            ? null
                            : () async {
                                final saved = await ref
                                    .read(brightspaceActionsProvider.notifier)
                                    .saveSelection({..._selected!});
                                if (saved && mounted) {
                                  unawaited(
                                    ref
                                        .read(
                                          brightspaceActionsProvider.notifier,
                                        )
                                        .autoSync(force: true),
                                  );
                                  _leave();
                                }
                              },
                        child: Text(
                          busy ? 'Saving…' : 'Save courses',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
