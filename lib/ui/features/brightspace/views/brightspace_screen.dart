import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/brightspace_account.dart';
import '../../../../domain/models/brightspace_coursework.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../../tasks/views/task_format.dart';
import '../view_models/brightspace_providers.dart';

class BrightspaceScreen extends ConsumerStatefulWidget {
  const BrightspaceScreen({super.key});

  @override
  ConsumerState<BrightspaceScreen> createState() => _BrightspaceScreenState();
}

class _BrightspaceScreenState extends ConsumerState<BrightspaceScreen> {
  final _address = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _login(String origin) async {
    ref.read(brightspaceActionsProvider.notifier).clearError();
    final connected = await context.push<bool>(
      '/brightspace/login',
      extra: origin,
    );
    if (connected == true && mounted) {
      context.push('/brightspace/courses');
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(brightspaceAccountProvider);
    final actions = ref.watch(brightspaceActionsProvider);
    final syncSummary = ref.watch(brightspaceSyncSummaryProvider);
    final busy = actions.isLoading || ref.watch(brightspaceAutoSyncingProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Brightspace')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
              children: [
                account.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stack) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Could not load the saved Brightspace connection.',
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => ref.invalidate(brightspaceAccountProvider),
                        child: const Text('Try again'),
                      ),
                      TextButton(
                        onPressed: busy ? null : _disconnect,
                        child: const Text('Remove saved connection'),
                      ),
                    ],
                  ),
                  data: (value) => value == null
                      ? _connectForm(busy)
                      : _connection(value, syncSummary, busy),
                ),
                if (actions.hasError) ...[
                  const SizedBox(height: 16),
                  Text(
                    actions.error.toString(),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                    semanticsLabel: actions.error.toString(),
                  ),
                ],
                if (busy) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _connectForm(bool busy) => TaskspaceCard(
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Connect your courses',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Enter your school’s Brightspace address, then sign in on its login page.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          TextFormField(
            key: const Key('brightspace-address'),
            controller: _address,
            enabled: !busy,
            keyboardType: TextInputType.url,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'Brightspace address',
              hintText: 'https://school.brightspace.com',
              prefixIcon: Icon(Icons.link_rounded, size: 19),
            ),
            validator: (value) {
              try {
                brightspaceOrigin(value ?? '');
                return null;
              } on FormatException catch (error) {
                return error.message;
              }
            },
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: busy
                ? null
                : () {
                    if (_form.currentState!.validate()) {
                      _login(brightspaceOrigin(_address.text).origin);
                    }
                  },
            icon: const Icon(Icons.login),
            label: const Text('Connect Brightspace'),
          ),
        ],
      ),
    ),
  );

  Widget _connection(
    BrightspaceAccount account,
    BrightspaceSyncSummary? syncSummary,
    bool busy,
  ) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final selectedCount = account.selectedCourseIds.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Account card
        TaskspaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: account.needsReconnect
                          ? tokens.highPriorityBg
                          : tokens.subtleSurface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      account.needsReconnect
                          ? Icons.sync_problem
                          : Icons.school_outlined,
                      size: 22,
                      color: account.needsReconnect
                          ? theme.colorScheme.error
                          : theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.displayName,
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          Uri.parse(account.origin).host,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusPill(
                    label: account.needsReconnect
                        ? 'Reconnect needed'
                        : 'Connected',
                    backgroundColor: account.needsReconnect
                        ? tokens.highPriorityBg
                        : tokens.successBg,
                    foregroundColor: account.needsReconnect
                        ? tokens.highPriorityFg
                        : tokens.successFg,
                  ),
                  if (account.lastSyncedAt != null)
                    Text(
                      'Last synced: ${formatDeadline(context, account.lastSyncedAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Coursework & sync card
        TaskspaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '$selectedCount ${selectedCount == 1 ? 'course' : 'courses'} selected',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Choose the courses you want to import coursework from.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (account.needsReconnect) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tokens.highPriorityBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Your Brightspace session expired. Reconnect to update your courses. Your saved selection is still here.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.highPriorityFg,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (account.needsReconnect)
                    FilledButton.icon(
                      onPressed: busy ? null : () => _login(account.origin),
                      icon: const Icon(Icons.login, size: 18),
                      label: const Text('Reconnect Brightspace'),
                    )
                  else
                    FilledButton.icon(
                      onPressed: busy || account.selectedCourseIds.isEmpty
                          ? null
                          : () => ref
                                .read(brightspaceActionsProvider.notifier)
                                .syncCoursework(),
                      icon: const Icon(Icons.sync, size: 18),
                      label: const Text('Sync coursework'),
                    ),
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () {
                            ref
                                .read(brightspaceActionsProvider.notifier)
                                .clearError();
                            context.push('/brightspace/courses');
                          },
                    child: const Text('Manage courses'),
                  ),
                  if (!account.needsReconnect)
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => ref
                                .read(brightspaceActionsProvider.notifier)
                                .refresh(),
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Refresh courses'),
                    ),
                ],
              ),
              if (!account.needsReconnect &&
                  account.selectedCourseIds.isEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Select at least one course to import assignments and quizzes.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (syncSummary != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tokens.subtleSurface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _syncSummaryMessage(syncSummary),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (syncSummary.partialCourseCount > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Some coursework tools were unavailable for ${syncSummary.partialCourseCount} ${syncSummary.partialCourseCount == 1 ? 'course' : 'courses'}.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (syncSummary.completionUnavailableCourseCount > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Could not check completion for some coursework. Those tasks kept their status.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Auto-sync & connection card
        TaskspaceCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                key: const Key('brightspace-auto-sync'),
                title: const Text('Auto-sync coursework'),
                subtitle: const Text(
                  'Sync automatically when saving courses, opening the app, and periodically in the background.',
                ),
                value: account.autoSyncEnabled,
                onChanged: busy
                    ? null
                    : (value) => ref
                          .read(brightspaceActionsProvider.notifier)
                          .setAutoSyncEnabled(value),
              ),
              const Divider(indent: 16, endIndent: 16),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                    ),
                    onPressed: busy ? null : _disconnect,
                    icon: const Icon(Icons.link_off_rounded, size: 18),
                    label: const Text('Disconnect Brightspace'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _syncSummaryMessage(BrightspaceSyncSummary summary) {
    if (summary.importedCount == 0 && summary.updatedCount == 0) {
      return 'Coursework is up to date.';
    }
    String count(int n, String noun) => '$n ${n == 1 ? noun : '${noun}s'}';
    final parts = <String>[
      if (summary.importedCount > 0)
        'imported ${count(summary.importedCount, 'task')}',
      if (summary.updatedCount > 0)
        'updated ${count(summary.updatedCount, 'task')}',
    ];
    final joined = parts.join(' and ');
    return 'Sync complete: $joined.';
  }

  Future<void> _disconnect() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Disconnect Brightspace?'),
        content: const Text(
          'This removes the saved connection and course selection from Taskspace. Your tasks stay saved. It does not sign you out on other devices.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref.read(brightspaceActionsProvider.notifier).disconnect();
    }
  }
}
