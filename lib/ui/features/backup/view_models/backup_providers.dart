import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../domain/models/planner_backup.dart';
import '../../brightspace/view_models/brightspace_providers.dart';
import '../../schedule/view_models/schedule_providers.dart';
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
      final backupRepo = ref.read(backupRepositoryProvider);
      final fileService = ref.read(backupFileServiceProvider);
      final backup = snapshot ?? await backupRepo.exportBackup();
      final saved = await fileService.saveBackupFile(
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
      final fileService = ref.read(backupFileServiceProvider);
      final raw = await fileService.pickBackupFile();
      if (raw == null) {
        if (ref.mounted) state = const AsyncData(null);
        return (backup: null, error: null);
      }
      final parsed = PlannerBackup.parseJson(
        raw.replaceFirst('\uFEFF', '').trim(),
      );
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
      return (
        backup: PlannerBackup.parseJson(raw.replaceFirst('\uFEFF', '').trim()),
        error: null,
      );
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
      final backupRepo = ref.read(backupRepositoryProvider);
      final brightspace = ref.read(brightspaceRepositoryProvider);
      final remindersMutex = ref.read(remindersMutexProvider);
      final taskRepo = ref.read(taskRepositoryProvider);
      final scheduleRepo = ref.read(scheduleRepositoryProvider);
      final orgRepo = ref.read(organizationRepositoryProvider);
      final prefsRepo = ref.read(preferencesRepositoryProvider);
      final scheduler = ref.read(reminderSchedulerProvider);
      final widgetUpdater = ref.read(homeWidgetUpdaterProvider);

      Future<BackupRestoreResult> runRestoreAndReconcile() {
        return remindersMutex.synchronized(() async {
          final existingTaskIds = mode == BackupRestoreMode.replace
              ? [for (final task in await taskRepo.listTasks()) task.id]
              : const <int>[];
          final existingScheduleIds = mode == BackupRestoreMode.replace
              ? [
                  for (final schedule in await scheduleRepo.listSchedules())
                    schedule.id,
                ]
              : const <int>[];

          final restoreResult = await backupRepo.restoreBackup(
            backup,
            mode: mode,
          );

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

          try {
            if (mode == BackupRestoreMode.replace) {
              for (final taskId in existingTaskIds) {
                await scheduler.cancelTaskReminder(taskId);
              }
              for (final scheduleId in existingScheduleIds) {
                await scheduler.cancelScheduleReminder(scheduleId);
              }
            }

            final prefs = await prefsRepo.load(forceRefresh: true);
            final currentTasks = await taskRepo.listTasks();
            final currentSchedules = await scheduleRepo.listSchedules();
            final currentCatalog = await orgRepo.getCatalog();

            await scheduler.resyncAll(
              tasks: currentTasks,
              schedules: currentSchedules,
              taskRemindersEnabled: prefs.taskRemindersEnabled,
              classRemindersEnabled: prefs.classRemindersEnabled,
              defaultTaskMinutes: prefs.defaultTaskReminderMinutes,
              defaultClassMinutes: prefs.defaultClassReminderMinutes,
              cancelUnscheduled: true,
            );
            await widgetUpdater.updateWidgets(
              tasks: currentTasks,
              schedules: currentSchedules,
              catalog: currentCatalog,
            );
          } catch (_) {
            // Post-commit reminder or widget errors must not report a
            // committed SQLite restore as failed or skip UI refresh.
          }
          return restoreResult;
        });
      }

      // Maintain strict lock order (brightspaceMutex -> remindersMutex).
      final result = mode == BackupRestoreMode.replace
          ? await brightspace.mutex.synchronized(runRestoreAndReconcile)
          : await runRestoreAndReconcile();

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

final backupActionsProvider = NotifierProvider<BackupActions, AsyncValue<void>>(
  BackupActions.new,
);
