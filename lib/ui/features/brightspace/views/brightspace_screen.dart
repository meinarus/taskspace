import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/brightspace_account.dart';
import '../../../../domain/models/brightspace_coursework.dart';
import '../../../../domain/models/task_organization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../../organization/view_models/organization_providers.dart';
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
    final catalog =
        ref.watch(organizationCatalogProvider).asData?.value ??
        const OrganizationCatalog([]);
    final replaceEpochAsync = ref.watch(brightspaceReplaceEpochProvider);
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
                      : _connection(
                          value,
                          syncSummary,
                          catalog,
                          replaceEpochAsync.asData?.value,
                          busy,
                        ),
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
    OrganizationCatalog catalog,
    int? dbReplaceEpoch,
    bool busy,
  ) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final selectedCount = account.selectedCourseIds.length;
    final effectiveFolders = dbReplaceEpoch == null
        ? account.importFolders
        : account.importFolders.reconcileWithEpoch(dbReplaceEpoch);
    final folderControlsDisabled = busy || dbReplaceEpoch == null;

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

        // 3. Import folders card
        _importFoldersCard(
          effectiveFolders,
          catalog,
          disabled: folderControlsDisabled,
        ),
        const SizedBox(height: 14),

        // 4. Auto-sync & connection card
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

  Widget _importFoldersCard(
    BrightspaceImportFolders folders,
    OrganizationCatalog catalog, {
    required bool disabled,
  }) {
    final theme = Theme.of(context);
    final assignmentsLive =
        folders.assignments.target == BrightspaceFolderTargetKind.folder &&
            folders.assignments.folderId != null
        ? catalog.nameOf(OrganizationKind.folder, folders.assignments.folderId)
        : null;
    final quizzesLive =
        folders.quizzes.target == BrightspaceFolderTargetKind.folder &&
            folders.quizzes.folderId != null
        ? catalog.nameOf(OrganizationKind.folder, folders.quizzes.folderId)
        : null;
    final isSharedFolder =
        assignmentsLive != null &&
        quizzesLive != null &&
        folders.assignments.folderId == folders.quizzes.folderId;

    return TaskspaceCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Import folders', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          TaskspaceSegmentedControl<BrightspaceImportFolderMode>(
            key: const Key('brightspace-import-folders-mode'),
            selected: folders.mode,
            options: const [
              SegmentOption(
                value: BrightspaceImportFolderMode.byKind,
                label: 'By type',
              ),
              SegmentOption(
                value: BrightspaceImportFolderMode.inbox,
                label: 'Inbox',
              ),
            ],
            onChanged: (mode) {
              if (disabled) return;
              ref
                  .read(brightspaceActionsProvider.notifier)
                  .updateImportFolders(folders.copyWith(mode: mode));
            },
          ),
          if (folders.mode == BrightspaceImportFolderMode.byKind) ...[
            const SizedBox(height: 8),
            _folderDestinationTile(
              tileKey: const Key('brightspace-folder-assignments'),
              kind: BrightspaceItemKind.assignment,
              label: 'Assignments',
              destination: folders.assignments,
              catalog: catalog,
              isSharedFolder: isSharedFolder,
              onTap: disabled
                  ? null
                  : () => _openFolderPicker(
                      BrightspaceItemKind.assignment,
                      folders,
                    ),
            ),
            const Divider(height: 1),
            _folderDestinationTile(
              tileKey: const Key('brightspace-folder-quizzes'),
              kind: BrightspaceItemKind.quiz,
              label: 'Quizzes',
              destination: folders.quizzes,
              catalog: catalog,
              isSharedFolder: isSharedFolder,
              onTap: disabled
                  ? null
                  : () => _openFolderPicker(BrightspaceItemKind.quiz, folders),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Applies to new imports. Existing tasks stay where you put them.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _folderDestinationTile({
    required Key tileKey,
    required BrightspaceItemKind kind,
    required String label,
    required BrightspaceFolderDestination destination,
    required OrganizationCatalog catalog,
    required bool isSharedFolder,
    required VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final (subtitle, isWarning) = _describeDestination(
      kind,
      destination,
      catalog,
      isSharedFolder: isSharedFolder,
    );
    return ListTile(
      key: tileKey,
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(
        subtitle,
        style: theme.textTheme.bodySmall?.copyWith(
          color: isWarning
              ? theme.colorScheme.error
              : theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }

  (String, bool) _describeDestination(
    BrightspaceItemKind kind,
    BrightspaceFolderDestination destination,
    OrganizationCatalog catalog, {
    required bool isSharedFolder,
  }) {
    switch (destination.target) {
      case BrightspaceFolderTargetKind.inbox:
        return ('Inbox', false);
      case BrightspaceFolderTargetKind.autoDefault:
        final fallback = kind == BrightspaceItemKind.quiz
            ? BrightspaceImportFolders.defaultQuizFolderName
            : BrightspaceImportFolders.defaultAssignmentFolderName;
        final name = destination.folderName?.trim().isNotEmpty == true
            ? destination.folderName!.trim()
            : fallback;
        return ('$name · Created on next sync', false);
      case BrightspaceFolderTargetKind.folder:
        final liveName = destination.folderId == null
            ? null
            : catalog.nameOf(OrganizationKind.folder, destination.folderId);
        if (liveName == null) {
          return ('Folder removed — using Inbox', true);
        }
        return (isSharedFolder ? '$liveName · Shared folder' : liveName, false);
    }
  }

  Future<void> _openFolderPicker(
    BrightspaceItemKind kind,
    BrightspaceImportFolders folders,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (_) =>
          _BrightspaceFolderPickerSheet(kind: kind, folders: folders),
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

class _BrightspaceFolderPickerSheet extends ConsumerStatefulWidget {
  const _BrightspaceFolderPickerSheet({
    required this.kind,
    required this.folders,
  });

  final BrightspaceItemKind kind;
  final BrightspaceImportFolders folders;

  @override
  ConsumerState<_BrightspaceFolderPickerSheet> createState() =>
      _BrightspaceFolderPickerSheetState();
}

class _BrightspaceFolderPickerSheetState
    extends ConsumerState<_BrightspaceFolderPickerSheet> {
  final _nameController = TextEditingController();
  bool _creatingNew = false;
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _selectDestination(
    BrightspaceFolderDestination destination,
  ) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    final ok = await ref
        .read(brightspaceActionsProvider.notifier)
        .updateImportFolders(
          widget.folders
              .copyWith(mode: BrightspaceImportFolderMode.byKind)
              .withDestination(widget.kind, destination),
        );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _submitting = false;
        _errorText = 'Could not update import folder. Try again.';
      });
    }
  }

  Future<void> _submitNewFolder() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    final error = await ref
        .read(brightspaceActionsProvider.notifier)
        .createAndSelectImportFolder(widget.kind, _nameController.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _submitting = false;
        _errorText = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final catalog =
        ref.watch(organizationCatalogProvider).asData?.value ??
        const OrganizationCatalog([]);
    final availableFolders = catalog.ofKind(OrganizationKind.folder);
    final current = widget.folders.destinationFor(widget.kind);
    final title = widget.kind == BrightspaceItemKind.quiz
        ? 'Quizzes folder'
        : 'Assignments folder';

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BottomSheetHeader(title: title),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        key: const Key('brightspace-folder-option-inbox'),
                        leading: const Icon(Icons.inbox_outlined),
                        title: const Text('Inbox (no folder)'),
                        trailing:
                            current.target == BrightspaceFolderTargetKind.inbox
                            ? Icon(
                                Icons.check_rounded,
                                color: theme.colorScheme.primary,
                              )
                            : null,
                        onTap: _submitting
                            ? null
                            : () => _selectDestination(
                                const BrightspaceFolderDestination.inbox(),
                              ),
                      ),
                      for (final folder in availableFolders)
                        ListTile(
                          key: Key('brightspace-folder-option-${folder.id}'),
                          leading: const Icon(Icons.folder_outlined),
                          title: Text(folder.name),
                          trailing:
                              current.target ==
                                      BrightspaceFolderTargetKind.folder &&
                                  current.folderId == folder.id
                              ? Icon(
                                  Icons.check_rounded,
                                  color: theme.colorScheme.primary,
                                )
                              : null,
                          onTap: _submitting
                              ? null
                              : () => _selectDestination(
                                  BrightspaceFolderDestination.folder(
                                    id: folder.id,
                                    name: folder.name,
                                  ),
                                ),
                        ),
                      const Divider(),
                      if (!_creatingNew)
                        ListTile(
                          key: const Key('brightspace-folder-new-button'),
                          leading: Icon(
                            Icons.create_new_folder_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: Text(
                            'New folder',
                            style: TextStyle(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onTap: _submitting
                              ? null
                              : () => setState(() {
                                  _creatingNew = true;
                                  _errorText = null;
                                }),
                        )
                      else ...[
                        const SizedBox(height: 8),
                        TextField(
                          key: const Key('brightspace-folder-new-input'),
                          controller: _nameController,
                          enabled: !_submitting,
                          autofocus: true,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submitNewFolder(),
                          decoration: InputDecoration(
                            labelText: 'Folder name',
                            hintText: 'e.g. Homework',
                            errorText: _errorText,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            TextButton(
                              onPressed: _submitting
                                  ? null
                                  : () => setState(() {
                                      _creatingNew = false;
                                      _errorText = null;
                                      _nameController.clear();
                                    }),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              key: const Key('brightspace-folder-new-submit'),
                              onPressed: _submitting ? null : _submitNewFolder,
                              child: const Text('Create & select'),
                            ),
                          ],
                        ),
                      ],
                      if (!_creatingNew && _errorText != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _errorText!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          'Manage or rename folders in Organization',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
