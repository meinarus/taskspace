import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_backup.dart';
import '../../organization/view_models/organization_providers.dart';
import '../../schedule/view_models/schedule_providers.dart';
import '../../tasks/view_models/task_providers.dart';
import '../view_models/backup_providers.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  BackupFeedback? _feedback;

  Future<void> _exportBackup() async {
    setState(() => _feedback = null);
    final feedback = await ref
        .read(backupActionsProvider.notifier)
        .exportBackup();
    if (!mounted) return;
    setState(() => _feedback = feedback);
  }

  Future<void> _startRestore() async {
    setState(() => _feedback = null);
    final picked = await ref
        .read(backupActionsProvider.notifier)
        .pickAndValidateBackup();
    if (!mounted) return;
    if (picked.error != null) {
      setState(() => _feedback = picked.error);
      return;
    }
    final backup = picked.backup;
    if (backup == null) return;

    final confirmed = await _confirmRestore(backup);
    if (confirmed != true || !mounted) return;

    final feedback = await ref
        .read(backupActionsProvider.notifier)
        .restoreBackup(backup);
    if (!mounted) return;
    setState(() => _feedback = feedback);
  }

  Future<bool?> _confirmRestore(PlannerBackup backup) {
    final localizations = MaterialLocalizations.of(context);
    final exportedDate = localizations.formatMediumDate(backup.exportedAt);
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace current data?'),
        content: Text(
          'Restore ${backup.tasks.length} tasks, '
          '${backup.schedules.length} classes, and '
          '${backup.groupCount} groups exported on $exportedDate? '
          'Your current local tasks, groups, and schedules will be replaced.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore backup'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = ref.watch(backupActionsProvider).isLoading;
    final tasks = ref.watch(tasksProvider).asData?.value ?? const [];
    final schedules = ref.watch(schedulesProvider).asData?.value ?? const [];
    final groups =
        ref.watch(organizationCatalogProvider).asData?.value.items ?? const [];

    return Scaffold(
      appBar: AppBar(title: const Text('Backup and restore')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Current planner data',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${tasks.length} tasks · '
                            '${schedules.length} classes · '
                            '${groups.length} groups',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_feedback != null) ...[
                    const SizedBox(height: 16),
                    _FeedbackBanner(feedback: _feedback!),
                  ],
                  const SizedBox(height: 16),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Export backup',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Save a JSON copy of your tasks, organization groups, '
                            'and class schedules. Brightspace sign-in sessions are '
                            'never included.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: busy ? null : _exportBackup,
                            icon: const Icon(Icons.upload_file_outlined),
                            label: const Text('Export backup'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Restore from backup',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Import a saved Taskspace JSON backup file. '
                            'Restoring replaces your current local tasks, groups, '
                            'and schedules while keeping your Brightspace connection.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: busy ? null : _startRestore,
                            icon: const Icon(Icons.restore_outlined),
                            label: const Text('Choose backup file'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({required this.feedback});

  final BackupFeedback feedback;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (Color bg, Color fg, IconData icon) = switch (feedback.kind) {
      BackupFeedbackKind.success => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
        Icons.check_circle_outline,
      ),
      BackupFeedbackKind.info => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
        Icons.info_outline,
      ),
      BackupFeedbackKind.error => (
        colors.errorContainer,
        colors.onErrorContainer,
        Icons.error_outline,
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(icon, color: fg),
            const SizedBox(width: 12),
            Expanded(
              child: Text(feedback.message, style: TextStyle(color: fg)),
            ),
          ],
        ),
      ),
    );
  }
}
