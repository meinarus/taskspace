import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/brightspace_account.dart';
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
    return DefaultTabController(
      key: ValueKey(tabs.map((tab) => tab.$1).join('|')),
      length: tabs.length,
      initialIndex: tabIndex < 0 ? 0 : tabIndex,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Select courses for coursework imports. You can change these anytime.',
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Deselecting a course stops future syncing. Tasks already imported stay saved.',
                  ),
                  if (account.needsReconnect) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Showing saved courses. Reconnect Brightspace to update this list.',
                    ),
                  ],
                  if (unavailableCount > 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      '$unavailableCount previously selected courses are no longer in this list. Saving will remove them from your selection.',
                    ),
                  ],
                  if (account.semesterDetailsUnavailable) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Some semester details could not be loaded. All accessible courses are still listed in All.',
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('course-search'),
                    enabled: !busy,
                    decoration: const InputDecoration(
                      labelText: 'Search courses',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) =>
                        setState(() => _query = value.trim().toLowerCase()),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              onTap: (index) => setState(() => _courseTab = tabs[index].$1),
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
          const SliverToBoxAdapter(
            child: Divider(height: 1, indent: 16, endIndent: 16),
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
            SliverList.builder(
              itemCount: courses.length,
              itemBuilder: (context, index) {
                final course = courses[index];
                return CheckboxListTile(
                  key: ValueKey('course-${course.id}'),
                  title: Text(course.name),
                  subtitle: course.code.isEmpty ? null : Text(course.code),
                  value: _selected!.contains(course.id),
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: busy
                      ? null
                      : (checked) => setState(() {
                          if (checked == true) {
                            _selected!.add(course.id);
                          } else {
                            _selected!.remove(course.id);
                          }
                        }),
                );
              },
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (error != null) ...[
                    Text(
                      error.toString(),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text('${_selected!.length} selected'),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final saved = await ref
                                .read(brightspaceActionsProvider.notifier)
                                .saveSelection({..._selected!});
                            if (saved && mounted) {
                              unawaited(
                                ref
                                    .read(brightspaceActionsProvider.notifier)
                                    .autoSync(force: true),
                              );
                              _leave();
                            }
                          },
                    child: Text(busy ? 'Saving…' : 'Save courses'),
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
