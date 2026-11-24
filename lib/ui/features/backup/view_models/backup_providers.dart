import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../domain/models/planner_backup.dart';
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

  Future<BackupFeedback> exportBackup() async {
    if (state.isLoading) {
      return const BackupFeedback(
        kind: BackupFeedbackKind.info,
        message: 'A backup operation is already in progress.',
      );
    }
    state = const AsyncLoading();
    try {
      final backup = await ref.read(backupRepositoryProvider).exportBackup();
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

  Future<BackupFeedback> restoreBackup(PlannerBackup backup) async {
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

      final result = await ref
          .read(backupRepositoryProvider)
          .restoreBackup(backup);

      final scheduler = ref.read(reminderSchedulerProvider);
      for (final task in existingTasks) {
        await scheduler.cancelTaskReminder(task.id);
      }
      for (final schedule in existingSchedules) {
        await scheduler.cancelScheduleReminder(schedule.id);
      }

      final restoredTasks = backup.toPlannerTasks();
      final restoredSchedules = backup.toClassScheduleEntries();
      final restoredCatalog = backup.toOrganizationCatalog();

      await scheduler.resyncAll(
        tasks: restoredTasks,
        schedules: restoredSchedules,
      );
      await ref
          .read(homeWidgetUpdaterProvider)
          .updateWidgets(
            tasks: restoredTasks,
            schedules: restoredSchedules,
            catalog: restoredCatalog,
          );

      if (ref.mounted) {
        ref.invalidate(taskProvider);
        ref.invalidate(scheduleProvider);
        state = const AsyncData(null);
      }

      return BackupFeedback(
        kind: BackupFeedbackKind.success,
        message:
            'Restored ${result.taskCount} tasks, '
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
