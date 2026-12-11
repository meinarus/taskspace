import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/planner_backup.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/surface_widgets.dart';
import '../view_models/backup_providers.dart';

Future<BackupFeedback?> showExportBackupDialog(BuildContext context) {
  return showDialog<BackupFeedback?>(
    context: context,
    builder: (context) => const _ExportBackupDialog(),
  );
}

Future<BackupFeedback?> showImportBackupDialog(BuildContext context) {
  return showDialog<BackupFeedback?>(
    context: context,
    builder: (context) => const _ImportBackupDialog(),
  );
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  return '${(bytes / 1024).toStringAsFixed(1)} KB';
}

class _ExportBackupDialog extends ConsumerStatefulWidget {
  const _ExportBackupDialog();

  @override
  ConsumerState<_ExportBackupDialog> createState() =>
      _ExportBackupDialogState();
}

class _ExportBackupDialogState extends ConsumerState<_ExportBackupDialog> {
  PlannerBackup? _snapshot;
  String? _jsonString;
  String? _loadError;
  bool _showJson = false;
  bool _copied = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final snapshot = await ref
          .read(backupActionsProvider.notifier)
          .buildSnapshot();
      final json = snapshot.toJsonString();
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _jsonString = json;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadError = 'Could not prepare backup data.');
    }
  }

  Future<void> _copyJson() async {
    final json = _jsonString;
    if (json == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: json));
    } catch (_) {
      return;
    }
    if (!mounted) return;
    HapticFeedback.lightImpact();
    setState(() => _copied = true);
  }

  Future<void> _saveFile() async {
    final snapshot = _snapshot;
    if (snapshot == null || _saving) return;
    setState(() => _saving = true);
    final feedback = await ref
        .read(backupActionsProvider.notifier)
        .exportBackup(snapshot: snapshot);
    if (!mounted) return;
    Navigator.of(context).pop(feedback);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    final snapshot = _snapshot;
    final json = _jsonString;
    final sizeBytes = json == null ? 0 : utf8.encode(json).length;

    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: const Text('Export backup'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Brightspace sign-in details are never included.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                if (_loadError != null)
                  Text(
                    _loadError!,
                    style: TextStyle(color: theme.colorScheme.error),
                  )
                else if (snapshot == null || json == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: tokens.subtleSurface,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.data_object_rounded,
                              size: 18,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                snapshot.suggestedFileName(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelLarge,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _formatBytes(sizeBytes),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${snapshot.tasks.length} tasks · '
                          '${snapshot.schedules.length} classes · '
                          '${snapshot.groupCount} groups',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: () => setState(() => _showJson = !_showJson),
                        icon: Icon(
                          _showJson
                              ? Icons.keyboard_arrow_up
                              : Icons.keyboard_arrow_down,
                          size: 18,
                        ),
                        label: Text(_showJson ? 'Hide JSON' : 'Preview JSON'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _copyJson,
                        icon: Icon(
                          _copied ? Icons.check : Icons.copy_rounded,
                          size: 16,
                        ),
                        label: Text(_copied ? 'Copied' : 'Copy JSON'),
                      ),
                    ],
                  ),
                  if (_showJson)
                    Container(
                      height: 160,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: tokens.subtleSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: tokens.cardBorder),
                      ),
                      child: SingleChildScrollView(
                        child: SelectableText(
                          json,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ),
                  if (_copied) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Copied backup JSON to clipboard.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: tokens.successFg,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: snapshot == null || _saving ? null : _saveFile,
            icon: const Icon(Icons.download_rounded, size: 16),
            label: Text(_saving ? 'Saving…' : 'Save file'),
          ),
        ],
      ),
    );
  }
}

class _ImportBackupDialog extends ConsumerStatefulWidget {
  const _ImportBackupDialog();

  @override
  ConsumerState<_ImportBackupDialog> createState() =>
      _ImportBackupDialogState();
}

class _ImportBackupDialogState extends ConsumerState<_ImportBackupDialog> {
  final _jsonController = TextEditingController();
  BackupRestoreMode _mode = BackupRestoreMode.merge;
  PlannerBackup? _pickedBackup;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _jsonController.dispose();
    super.dispose();
  }

  Future<void> _chooseFile() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final picked = await ref
        .read(backupActionsProvider.notifier)
        .pickAndValidateBackup();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (picked.error != null) {
        _error = picked.error!.message;
        _pickedBackup = null;
      } else if (picked.backup != null) {
        _pickedBackup = picked.backup;
        _jsonController.clear();
      }
    });
  }

  Future<void> _pasteClipboard() async {
    ClipboardData? data;
    try {
      data = await Clipboard.getData(Clipboard.kTextPlain);
    } catch (_) {
      return;
    }
    final text = data?.text;
    if (text == null || text.trim().isEmpty || !mounted) return;
    setState(() {
      _jsonController.text = text;
      _pickedBackup = null;
      _error = null;
    });
  }

  Future<void> _import() async {
    if (_busy) return;
    PlannerBackup? backup = _pickedBackup;
    if (backup == null) {
      final raw = _jsonController.text.trim();
      if (raw.isEmpty) {
        setState(() => _error = 'Choose a backup file or paste backup JSON.');
        return;
      }
      final validated = ref
          .read(backupActionsProvider.notifier)
          .validateBackupText(raw);
      if (validated.error != null) {
        setState(() => _error = validated.error!.message);
        return;
      }
      backup = validated.backup;
    }
    if (backup == null) return;

    if (_mode == BackupRestoreMode.replace) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace current data?'),
          content: Text(
            'This will replace your local planner data with '
            '${backup!.tasks.length} tasks, '
            '${backup.schedules.length} classes, and '
            '${backup.groupCount} groups. Your Brightspace sign-in will be kept.',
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
              child: const Text('Replace data'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    final feedback = await ref
        .read(backupActionsProvider.notifier)
        .restoreBackup(backup, mode: _mode);
    if (!mounted) return;
    Navigator.of(context).pop(feedback);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: const Text('Import backup'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : _chooseFile,
                  icon: const Icon(Icons.upload_file_outlined, size: 18),
                  label: Text(
                    _pickedBackup == null
                        ? 'Choose backup file'
                        : 'File ready (${_pickedBackup!.tasks.length} tasks, '
                              '${_pickedBackup!.schedules.length} classes)',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Or paste JSON',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : _pasteClipboard,
                      icon: const Icon(Icons.content_paste_rounded, size: 15),
                      label: const Text('Paste'),
                    ),
                  ],
                ),
                TextField(
                  key: const ValueKey('import-backup-json'),
                  controller: _jsonController,
                  enabled: !_busy,
                  minLines: 2,
                  maxLines: 4,
                  onChanged: (_) {
                    if (_pickedBackup != null || _error != null) {
                      setState(() {
                        _pickedBackup = null;
                        _error = null;
                      });
                    }
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  'RESTORATION MODE',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                RadioGroup<BackupRestoreMode>(
                  groupValue: _mode,
                  onChanged: (value) {
                    if (!_busy && value != null) {
                      setState(() => _mode = value);
                    }
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _RestoreModeTile(
                        value: BackupRestoreMode.merge,
                        title: 'Merge with current data',
                        subtitle:
                            'Adds new items without removing existing entries.',
                        selected: _mode == BackupRestoreMode.merge,
                        onTap: _busy
                            ? null
                            : () => setState(
                                () => _mode = BackupRestoreMode.merge,
                              ),
                      ),
                      const SizedBox(height: 8),
                      _RestoreModeTile(
                        value: BackupRestoreMode.replace,
                        title: 'Replace current planner data',
                        subtitle:
                            'Overwrites all current local planner records.',
                        selected: _mode == BackupRestoreMode.replace,
                        onTap: _busy
                            ? null
                            : () => setState(
                                () => _mode = BackupRestoreMode.replace,
                              ),
                      ),
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: _busy ? null : _import,
            icon: _busy
                ? const SizedBox.square(
                    dimension: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check, size: 16),
            label: Text(_busy ? 'Importing…' : 'Import'),
          ),
        ],
      ),
    );
  }
}

class _RestoreModeTile extends StatelessWidget {
  const _RestoreModeTile({
    required this.value,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final BackupRestoreMode value;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = TaskspaceColors.of(context);
    return TaskspaceCard(
      padding: const EdgeInsets.all(12),
      radius: 14,
      backgroundColor: selected
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.45)
          : tokens.subtleSurface,
      borderColor: selected ? theme.colorScheme.primary : tokens.cardBorder,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Radio<BackupRestoreMode>(
            value: value,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
