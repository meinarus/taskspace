import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../domain/models/planner_backup.dart';
import '../../brightspace/view_models/brightspace_providers.dart';
import '../../schedule/view_models/schedule_providers.dart';
import '../../settings/view_models/settings_providers.dart';
import '../../tasks/view_models/task_providers.dart';

enum BackupFeedbackKind { success, info, error }

class BackupFeedback {
  const BackupFeedback({required this.kind, required this.message});

  final BackupFeedbackKind kind;
  final String message;
}

class BackupActions extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<PlannerBackup> buildSnapshot() =>
      ref.read(backupRepositoryProvider).exportBackup();

  Future<BackupFeedback> exportBackup({PlannerBackup? snapshot}) async {
    if (state.isLoading) {
      return const BackupFeedback(
        kind: BackupFeedbackKind.info,
        message: 'A backup operation is already in progress.',
      );
    }
    state = const AsyncLoading();
    try {
      final backup =
          snapshot ?? await ref.read(backupRepositoryProvider).exportBackup();
      final saved = await ref
          .read(backupFileServiceProvider)
          .saveBackupFile(
            suggestedName: backup.suggestedFileName(),
            content: backup.toJsonString(),
          );
      if (ref.mounted) state = const AsyncData(null);
      if (!saved) {
        return const BackupFeedback(
          kind: BackupFeedbackKind.info,
          message: 'Export cancelled.',
        );
      }
      return BackupFeedback(
        kind: BackupFeedbackKind.success,
        message:
            'Exported ${backup.tasks.length} tasks, '
            '${backup.schedules.length} classes, and '
            '${backup.groupCount} groups.',
      );
    } catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return BackupFeedback(
        kind: BackupFeedbackKind.error,
        message: _friendlyMessage(error, 'Could not export backup.'),
      );
    }
  }

  Future<({PlannerBackup? backup, BackupFeedback? error})>
  pickAndValidateBackup() async {
    if (state.isLoading) {
      return (
        backup: null,
        error: const BackupFeedback(
          kind: BackupFeedbackKind.info,
          message: 'A backup operation is already in progress.',
        ),
      );
    }
    state = const AsyncLoading();
    try {
      final raw = await ref.read(backupFileServiceProvider).pickBackupFile();
      if (raw == null) {
        if (ref.mounted) state = const AsyncData(null);
        return (backup: null, error: null);
      }
      final parsed = PlannerBackup.parseJson(raw);
      if (ref.mounted) state = const AsyncData(null);
      return (backup: parsed, error: null);
    } catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return (
        backup: null,
        error: BackupFeedback(
          kind: BackupFeedbackKind.error,
          message: _friendlyMessage(
            error,
            'Selected file is not a valid Taskspace backup.',
          ),
        ),
      );
    }
  }

  ({PlannerBackup? backup, BackupFeedback? error}) validateBackupText(
    String raw,
  ) {
    try {
      return (backup: PlannerBackup.parseJson(raw), error: null);
    } catch (error) {
      return (
        backup: null,
        error: BackupFeedback(
          kind: BackupFeedbackKind.error,
          message: _friendlyMessage(
            error,
            'Pasted JSON is not a valid Taskspace backup.',
          ),
        ),
      );
    }
  }

  Future<BackupFeedback> restoreBackup(
    PlannerBackup backup, {
    BackupRestoreMode mode = BackupRestoreMode.replace,
  }) async {
    if (state.isLoading) {
      return const BackupFeedback(
        kind: BackupFeedbackKind.info,
        message: 'A backup operation is already in progress.',
      );
    }
    state = const AsyncLoading();
    try {
      final existingTasks =
          ref.read(tasksProvider).asData?.value ??
          await ref.read(taskRepositoryProvider).watchTasks().first;
      final existingSchedules =
          ref.read(schedulesProvider).asData?.value ??
          await ref.read(scheduleRepositoryProvider).watchSchedules().first;

      final brightspace = ref.read(brightspaceRepositoryProvider);
      Future<BackupRestoreResult> runRestore() async {
        final restoreResult = await ref
            .read(backupRepositoryProvider)
            .restoreBackup(backup, mode: mode);
        if (mode == BackupRestoreMode.replace &&
            restoreResult.preRestoreEpoch != null &&
            restoreResult.newReplaceEpoch != null) {
          try {
            await brightspace.resetBoundImportFolderIdsForReplace(
              preRestoreEpoch: restoreResult.preRestoreEpoch!,
              liveFolderNames: restoreResult.liveFolderNames,
              newReplaceEpoch: restoreResult.newReplaceEpoch!,
            );
          } catch (_) {
            // A secure-storage failure must not mask a committed SQLite
            // restore; reconcileWithEpoch still guards every read/save/sync.
          }
        }
        return restoreResult;
      }

      final result = mode == BackupRestoreMode.replace
          ? await brightspace.mutex.synchronized(runRestore)
          : await runRestore();

      final scheduler = ref.read(reminderSchedulerProvider);
      if (mode == BackupRestoreMode.replace) {
        for (final task in existingTasks) {
          await scheduler.cancelTaskReminder(task.id);
        }
        for (final schedule in existingSchedules) {
          await scheduler.cancelScheduleReminder(schedule.id);
        }
      }

      final prefs = ref.read(appPreferencesProvider);
      final currentTasks = mode == BackupRestoreMode.replace
          ? backup.toPlannerTasks()
          : (ref.read(tasksProvider).asData?.value ??
                await ref.read(taskRepositoryProvider).watchTasks().first);
      final currentSchedules = mode == BackupRestoreMode.replace
          ? backup.toClassScheduleEntries()
          : (ref.read(schedulesProvider).asData?.value ??
                await ref
                    .read(scheduleRepositoryProvider)
                    .watchSchedules()
                    .first);
      final currentCatalog = mode == BackupRestoreMode.replace
          ? backup.toOrganizationCatalog()
          : await ref.read(organizationRepositoryProvider).watchCatalog().first;

      await scheduler.resyncAll(
        tasks: prefs.taskRemindersEnabled ? currentTasks : const [],
        schedules: prefs.classRemindersEnabled ? currentSchedules : const [],
      );
      await ref
          .read(homeWidgetUpdaterProvider)
          .updateWidgets(
            tasks: currentTasks,
            schedules: currentSchedules,
            catalog: currentCatalog,
          );

      if (ref.mounted) {
        ref.invalidate(taskProvider);
        ref.invalidate(scheduleProvider);
        if (mode == BackupRestoreMode.replace) {
          ref.invalidate(brightspaceAccountProvider);
          ref.invalidate(brightspaceReplaceEpochProvider);
        }
        state = const AsyncData(null);
      }

      final verb = mode == BackupRestoreMode.merge ? 'Merged' : 'Restored';
      return BackupFeedback(
        kind: BackupFeedbackKind.success,
        message:
            '$verb ${result.taskCount} tasks, '
            '${result.scheduleCount} classes, and '
            '${result.groupCount} groups.',
      );
    } catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
      return BackupFeedback(
        kind: BackupFeedbackKind.error,
        message: _friendlyMessage(error, 'Could not restore backup.'),
      );
    }
  }

  static String _friendlyMessage(Object error, String fallback) {
    if (error is PlannerBackupException) return error.message;
    final message = error.toString();
    return message.isEmpty ? fallback : message;
  }
}

final backupActionsProvider =
    NotifierProvider.autoDispose<BackupActions, AsyncValue<void>>(
      BackupActions.new,
    );
