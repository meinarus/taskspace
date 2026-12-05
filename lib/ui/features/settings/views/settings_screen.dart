import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../domain/models/app_preferences.dart';
import '../../../../domain/models/brightspace_account.dart';
import '../../../../domain/models/brightspace_coursework.dart';
import '../../../../domain/models/planner_task.dart';
import '../../../../domain/models/reminder.dart';
import '../../../../domain/models/task_organization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../../backup/view_models/backup_providers.dart';
import '../../backup/views/backup_dialogs.dart';
import '../../brightspace/view_models/brightspace_providers.dart';
import '../../organization/view_models/organization_providers.dart';
import '../../tasks/view_models/task_providers.dart';
import '../../tasks/views/task_format.dart';
import '../view_models/settings_providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _openBrightspaceUrlDialog(BuildContext context) async {
    final origin = await showDialog<String>(
      context: context,
      builder: (context) => const _BrightspaceUrlDialog(),
    );
    if (origin == null || !context.mounted) return;
    final connected = await context.push<bool>(
      '/brightspace/login',
      extra: origin,
    );
    if (connected == true && context.mounted) {
      context.push('/brightspace/courses');
    }
  }

  Future<void> _showDefaultReminderPicker(
    BuildContext context, {
    required String title,
    required int? currentMinutes,
    required List<int> presets,
    required String nullOptionLabel,
    required String atZeroLabel,
    required Future<void> Function(int? minutes) onSelected,
  }) async {
    final normalizedCurrent =
        currentMinutes != null &&
            currentMinutes <= 0 &&
            !presets.contains(currentMinutes)
        ? null
        : currentMinutes;
    final options = <_DefaultReminderSelection>[
      const _DefaultReminderSelection(null),
      for (final minutes in presets) _DefaultReminderSelection(minutes),
      if (normalizedCurrent != null && !presets.contains(normalizedCurrent))
        _DefaultReminderSelection(normalizedCurrent),
    ];
    final picked = await showModalBottomSheet<_DefaultReminderSelection>(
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
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                    itemCount: options.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 2),
                    itemBuilder: (context, index) {
                      final option = options[index];
                      final selected = option.minutes == normalizedCurrent;
                      final label = option.minutes == null
                          ? nullOptionLabel
                          : formatReminderOffset(
                              option.minutes,
                              atZeroLabel: atZeroLabel,
                            );
                      return ListTile(
                        selected: selected,
                        leading: Icon(
                          option.minutes == null
                              ? Icons.notifications_off_outlined
                              : Icons.notifications_none_outlined,
                          size: 20,
                        ),
                        title: Text(
                          label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: selected
                            ? Icon(
                                Icons.check_rounded,
                                color: theme.colorScheme.primary,
                              )
                            : null,
                        onTap: () => Navigator.pop(context, option),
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
    if (picked != null && context.mounted) {
      await onSelected(picked.minutes);
    }
  }

  Future<void> _showRecurringTasksSheet(
    BuildContext context,
    List<PlannerTask> repeating,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BottomSheetHeader(title: 'Recurring tasks'),
              if (repeating.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  child: Text(
                    'No repeating tasks yet. Set a repeat rule on any task with a deadline.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: repeating.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final task = repeating[index];
                      return TaskspaceCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        radius: 14,
                        onTap: () {
                          Navigator.pop(context);
                          context.push('/tasks/${task.id}');
                        },
                        child: Row(
                          children: [
                            Icon(
                              Icons.repeat,
                              size: 18,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    task.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${task.repeat!.label} · ${formatDeadline(context, task.dueAt)}',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right, size: 18),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _brightspaceStatusSubtitle(
    BuildContext context,
    BrightspaceAccount? account,
    BrightspaceSyncSummary? summary,
    bool syncing,
  ) {
    if (account == null) {
      return 'Connect to import assignments and quizzes';
    }
    if (syncing) return 'Syncing coursework…';
    if (account.needsReconnect) return 'Session expired';
    if (summary != null) {
      final time = formatDeadline(context, summary.syncedAt);
      if (summary.importedCount == 0 && summary.updatedCount == 0) {
        return 'Up to date · $time';
      }
      final parts = <String>[
        if (summary.importedCount > 0) '${summary.importedCount} new',
        if (summary.updatedCount > 0) '${summary.updatedCount} updated',
      ];
      return 'Synced ${parts.join(', ')} · $time';
    }
    if (account.lastSyncedAt != null) {
      return 'Last synced · ${formatDeadline(context, account.lastSyncedAt)}';
    }
    return 'Not synced yet';
  }

  Widget _buildBrightspacePrimaryAction(
    BuildContext context,
    WidgetRef ref, {
    required BrightspaceAccount account,
    required bool busy,
  }) {
    if (account.needsReconnect) {
      return FilledButton.icon(
        onPressed: busy
            ? null
            : () => context.push('/brightspace/login', extra: account.origin),
        icon: const Icon(Icons.login_rounded, size: 18),
        label: const Text(
          'Reconnect',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }
    if (account.selectedCourseIds.isEmpty) {
      return FilledButton.icon(
        onPressed: busy ? null : () => context.push('/brightspace/courses'),
        icon: const Icon(Icons.checklist_rounded, size: 18),
        label: const Text(
          'Choose courses',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }
    return FilledButton.icon(
      onPressed: busy
          ? null
          : () =>
                ref.read(brightspaceActionsProvider.notifier).syncCoursework(),
      icon: busy
          ? const SizedBox.square(
              dimension: 15,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.sync_rounded, size: 18),
      label: Text(
        busy ? 'Syncing…' : 'Sync now',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  void _showFeedback(BuildContext context, BackupFeedback? feedback) {
    if (feedback == null || !context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(feedback.message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final prefs = ref.watch(appPreferencesProvider);
    final settingsActions = ref.read(settingsActionsProvider.notifier);
    final catalog =
        ref.watch(organizationCatalogProvider).asData?.value ??
        const OrganizationCatalog();
    final tasks = ref.watch(tasksProvider).asData?.value ?? const [];
    final repeatingTasks = tasks
        .where((task) => !task.isCompleted && task.repeat != null)
        .toList();
    final brightspaceAccount = ref
        .watch(brightspaceAccountProvider)
        .asData
        ?.value;
    final brightspaceSummary = ref.watch(brightspaceSyncSummaryProvider);
    final brightspaceBusy =
        ref.watch(brightspaceActionsProvider).isLoading ||
        ref.watch(brightspaceAutoSyncingProvider);

    final subjectCount = catalog.ofKind(OrganizationKind.subject).length;
    final folderCount = catalog.ofKind(OrganizationKind.folder).length;
    final tagCount = catalog.ofKind(OrganizationKind.label).length;
    final notificationsAllowed =
        ref.watch(notificationsPermissionAllowedProvider).asData?.value ?? true;
    final anyNotificationToggleEnabled =
        prefs.taskRemindersEnabled ||
        prefs.classRemindersEnabled ||
        (brightspaceAccount != null && prefs.reconnectNotificationsEnabled);
    final showNotificationsBlockedBanner =
        !notificationsAllowed && anyNotificationToggleEnabled;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
              children: [
                // 1. Brightspace
                TaskspaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: tokens.subtleSurface,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.school_outlined,
                              size: 20,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Brightspace',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          color: tokens.subtleSurface,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    if (brightspaceAccount != null &&
                                        brightspaceBusy)
                                      SizedBox.square(
                                        dimension: 12,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: theme.colorScheme.primary,
                                        ),
                                      )
                                    else
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: brightspaceAccount == null
                                              ? theme.colorScheme.outline
                                              : brightspaceAccount
                                                    .needsReconnect
                                              ? theme.colorScheme.error
                                              : tokens.successFg,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            brightspaceAccount == null
                                                ? 'Not connected'
                                                : brightspaceAccount
                                                      .needsReconnect
                                                ? 'Reconnect needed'
                                                : brightspaceAccount
                                                      .displayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleSmall,
                                          ),
                                          Text(
                                            _brightspaceStatusSubtitle(
                                              context,
                                              brightspaceAccount,
                                              brightspaceSummary,
                                              brightspaceBusy,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color:
                                                      brightspaceAccount
                                                              ?.needsReconnect ==
                                                          true
                                                      ? theme.colorScheme.error
                                                      : theme
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (brightspaceAccount != null && brightspaceBusy)
                                const LinearProgressIndicator(minHeight: 2),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (brightspaceAccount == null)
                        FilledButton.icon(
                          onPressed: brightspaceBusy
                              ? null
                              : () => _openBrightspaceUrlDialog(context),
                          icon: const Icon(Icons.login_rounded, size: 18),
                          label: const Text('Connect Brightspace'),
                        )
                      else
                        ResponsiveActionRow(
                          first: _buildBrightspacePrimaryAction(
                            context,
                            ref,
                            account: brightspaceAccount,
                            busy: brightspaceBusy,
                          ),
                          second: OutlinedButton(
                            onPressed: () => context.push('/brightspace'),
                            child: const Text(
                              'Manage',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 2. Appearance
                TaskspaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Appearance', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 12),
                      TaskspaceSegmentedControl<AppThemePreference>(
                        options: const [
                          SegmentOption(
                            value: AppThemePreference.system,
                            label: 'System',
                            icon: Icons.brightness_auto_outlined,
                          ),
                          SegmentOption(
                            value: AppThemePreference.light,
                            label: 'Light',
                            icon: Icons.light_mode_outlined,
                          ),
                          SegmentOption(
                            value: AppThemePreference.dark,
                            label: 'Dark',
                            icon: Icons.dark_mode_outlined,
                          ),
                        ],
                        selected: prefs.themePreference,
                        onChanged: settingsActions.setThemePreference,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 3. Organization
                TaskspaceCard(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: Text(
                          'Organization',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      ListTile(
                        leading: Icon(
                          Icons.folder_copy_outlined,
                          size: 20,
                          color: theme.colorScheme.primary,
                        ),
                        title: Text(
                          'Subjects, folders & tags',
                          style: theme.textTheme.bodyLarge,
                        ),
                        subtitle: Text(
                          '$subjectCount ${subjectCount == 1 ? 'subject' : 'subjects'} · '
                          '$folderCount ${folderCount == 1 ? 'folder' : 'folders'} · '
                          '$tagCount ${tagCount == 1 ? 'tag' : 'tags'}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right,
                          size: 20,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        onTap: () => context.push('/organization'),
                      ),
                      const Divider(indent: 52, endIndent: 16),
                      _SettingsLinkRow(
                        icon: Icons.repeat,
                        title: 'Recurring tasks',
                        count: repeatingTasks.length,
                        onTap: () =>
                            _showRecurringTasksSheet(context, repeatingTasks),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 4. Notifications
                TaskspaceCard(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: Text(
                          'Notifications',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      if (showNotificationsBlockedBanner) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: tokens.highPriorityBg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.notifications_off_outlined,
                                      size: 18,
                                      color: tokens.highPriorityFg,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Notifications are off in Android settings. Allow notifications for Taskspace to receive reminders.',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: tokens.highPriorityFg,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    style: TextButton.styleFrom(
                                      foregroundColor: tokens.highPriorityFg,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () async {
                                      await ref
                                          .read(reminderSchedulerProvider)
                                          .openNotificationSettings();
                                      if (context.mounted) {
                                        ref.invalidate(
                                          notificationsPermissionAllowedProvider,
                                        );
                                      }
                                    },
                                    child: const Text('Open settings'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      SwitchListTile(
                        title: const Text('Task reminders'),
                        subtitle: const Text('Notify when tasks are due'),
                        value: prefs.taskRemindersEnabled,
                        onChanged: settingsActions.setTaskRemindersEnabled,
                      ),
                      if (prefs.taskRemindersEnabled)
                        _ReminderLeadTimeRow(
                          rowKey: const Key('settings-default-task-reminder'),
                          label: 'Default early reminder',
                          valueLabel:
                              prefs.defaultTaskReminderMinutes == null ||
                                  prefs.defaultTaskReminderMinutes! <= 0
                              ? 'None'
                              : formatReminderOffset(
                                  prefs.defaultTaskReminderMinutes,
                                ),
                          onTap: () => _showDefaultReminderPicker(
                            context,
                            title: 'Default early reminder',
                            currentMinutes: prefs.defaultTaskReminderMinutes,
                            presets: taskEarlyReminderPresets,
                            nullOptionLabel: 'None',
                            atZeroLabel: 'At deadline',
                            onSelected:
                                settingsActions.setDefaultTaskReminderMinutes,
                          ),
                        ),
                      const Divider(indent: 16, endIndent: 16),
                      SwitchListTile(
                        title: const Text('Class reminders'),
                        value: prefs.classRemindersEnabled,
                        onChanged: settingsActions.setClassRemindersEnabled,
                      ),
                      if (prefs.classRemindersEnabled)
                        _ReminderLeadTimeRow(
                          rowKey: const Key('settings-default-class-reminder'),
                          label: 'Default lead time',
                          valueLabel: prefs.defaultClassReminderMinutes == null
                              ? 'Manual only'
                              : formatReminderOffset(
                                  prefs.defaultClassReminderMinutes,
                                  atZeroLabel: 'At class time',
                                ),
                          onTap: () => _showDefaultReminderPicker(
                            context,
                            title: 'Class reminder lead time',
                            currentMinutes: prefs.defaultClassReminderMinutes,
                            presets: classReminderPresets,
                            nullOptionLabel: 'Manual only',
                            atZeroLabel: 'At class time',
                            onSelected:
                                settingsActions.setDefaultClassReminderMinutes,
                          ),
                        ),
                      if (brightspaceAccount != null) ...[
                        const Divider(indent: 16, endIndent: 16),
                        SwitchListTile(
                          title: const Text('Reconnect alerts'),
                          subtitle: const Text(
                            'When Brightspace session expires',
                          ),
                          value: prefs.reconnectNotificationsEnabled,
                          onChanged:
                              settingsActions.setReconnectNotificationsEnabled,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 5. Backup & Restore
                TaskspaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Backup & restore',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 14),
                      ResponsiveActionRow(
                        first: OutlinedButton.icon(
                          onPressed: () async {
                            final feedback = await showExportBackupDialog(
                              context,
                            );
                            if (context.mounted) {
                              _showFeedback(context, feedback);
                            }
                          },
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text(
                            'Export',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        second: OutlinedButton.icon(
                          onPressed: () async {
                            final feedback = await showImportBackupDialog(
                              context,
                            );
                            if (context.mounted) {
                              _showFeedback(context, feedback);
                            }
                          },
                          icon: const Icon(Icons.upload_rounded, size: 18),
                          label: const Text(
                            'Import',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Center(
                  child: Text(
                    'Taskspace v0.1.0',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DefaultReminderSelection {
  const _DefaultReminderSelection(this.minutes);

  final int? minutes;
}

class _ReminderLeadTimeRow extends StatelessWidget {
  const _ReminderLeadTimeRow({
    required this.rowKey,
    required this.label,
    required this.valueLabel,
    required this.onTap,
  });

  final Key rowKey;
  final String label;
  final String valueLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    return InkWell(
      key: rowKey,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: tokens.subtleSurface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        valueLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsLinkRow extends StatelessWidget {
  const _SettingsLinkRow({
    required this.icon,
    required this.title,
    required this.count,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    return ListTile(
      leading: Icon(icon, size: 20, color: theme.colorScheme.primary),
      title: Text(title, style: theme.textTheme.bodyLarge),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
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
          const SizedBox(width: 4),
          Icon(
            Icons.chevron_right,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

class _BrightspaceUrlDialog extends StatefulWidget {
  const _BrightspaceUrlDialog();

  @override
  State<_BrightspaceUrlDialog> createState() => _BrightspaceUrlDialogState();
}

class _BrightspaceUrlDialogState extends State<_BrightspaceUrlDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Brightspace address'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Enter your school’s Brightspace URL to sign in and sync coursework.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('settings-brightspace-url'),
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'School URL',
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
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.pop(
                context,
                brightspaceOrigin(_controller.text).origin,
              );
            }
          },
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
