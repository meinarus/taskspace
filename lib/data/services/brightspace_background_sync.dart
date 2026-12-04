import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../../domain/models/app_preferences.dart';
import '../../domain/models/brightspace_account.dart';
import '../../domain/models/brightspace_coursework.dart';
import '../../domain/models/task_organization.dart';
import '../database/app_database.dart';
import '../database/database_connection.dart';
import '../repositories/brightspace_repository.dart';
import '../repositories/drift_organization_repository.dart';
import '../repositories/drift_schedule_repository.dart';
import '../repositories/drift_task_repository.dart';
import '../repositories/organization_repository.dart';
import '../repositories/preferences_repository.dart';
import '../repositories/task_repository.dart';
import 'brightspace_api.dart';
import 'brightspace_storage.dart';
import 'brightspace_sync_scheduler.dart';
import 'home_widget_updater.dart';
import 'reminder_scheduler.dart';
import 'taskspace_mutex.dart';

class BrightspaceSyncOutcome {
  const BrightspaceSyncOutcome({this.summary, this.retryLater = false});

  final BrightspaceSyncSummary? summary;
  final bool retryLater;
}

Future<BrightspaceSyncOutcome> runBrightspaceCourseworkSync({
  required BrightspaceRepository brightspace,
  required TaskRepository tasks,
  required ReminderScheduler reminders,
  OrganizationRepository? organization,
  BrightspaceSyncScheduler? syncScheduler,
  PreferencesRepository? preferencesRepository,
  TaskspaceMutex? remindersMutex,
  Future<bool> Function()? shouldNotifyReconnect,
  DateTime Function()? clock,
  bool requireAutoSyncEnabled = false,
  Duration? minInterval,
}) async {
  final snapshot = await brightspace.readAccount();
  if (snapshot == null) {
    throw const BrightspaceException(BrightspaceFailure.expired);
  }
  if (requireAutoSyncEnabled && !snapshot.autoSyncEnabled) {
    return const BrightspaceSyncOutcome();
  }
  if (snapshot.needsReconnect || snapshot.selectedCourseIds.isEmpty) {
    return const BrightspaceSyncOutcome();
  }
  final now = (clock ?? DateTime.now)();
  if (minInterval != null &&
      snapshot.lastSyncedAt != null &&
      now.difference(snapshot.lastSyncedAt!) < minInterval) {
    return const BrightspaceSyncOutcome();
  }

  late final BrightspaceCourseworkResult fetched;
  try {
    fetched = await brightspace.fetchSelectedCoursework(
      expectedOrigin: snapshot.origin,
      expectedUserId: snapshot.userId,
      expectedConnectionToken: snapshot.connectionToken,
      markExpiredOnFailure: false,
    );
  } on BrightspaceException catch (error) {
    if (error.kind == BrightspaceFailure.expired) {
      final expiredForCurrentSession = await brightspace.mutex.synchronized(
        () async {
          final marked = await brightspace.markNeedsReconnectIfTokenMatches(
            origin: snapshot.origin,
            userId: snapshot.userId,
            connectionToken: snapshot.connectionToken,
          );
          if (!marked) return false;
          if (syncScheduler != null) {
            try {
              await syncScheduler.cancel();
            } catch (_) {
              // Ignore scheduler cancel errors during expiry handling.
            }
          }
          if (shouldNotifyReconnect != null) {
            try {
              if (await shouldNotifyReconnect()) {
                await reminders.showBrightspaceReconnectNotification();
              }
            } catch (_) {
              // Ignore notification errors during expiry handling.
            }
          }
          return true;
        },
      );
      if (!expiredForCurrentSession) {
        // The connection was replaced or disconnected while the fetch was in
        // flight; do not cancel the new session's sync or emit a stale alert.
        return const BrightspaceSyncOutcome();
      }
    }
    rethrow;
  }

  return brightspace.mutex.synchronized(() async {
    final currentAccount = await brightspace.readAccount();
    if (currentAccount == null ||
        currentAccount.origin != snapshot.origin ||
        currentAccount.userId != snapshot.userId ||
        currentAccount.connectionToken != snapshot.connectionToken) {
      return const BrightspaceSyncOutcome();
    }
    if (requireAutoSyncEnabled && !currentAccount.autoSyncEnabled) {
      return const BrightspaceSyncOutcome();
    }
    if (currentAccount.needsReconnect ||
        currentAccount.selectedCourseIds.isEmpty) {
      return const BrightspaceSyncOutcome();
    }

    final allowedCourseIds = currentAccount.selectedCourseIds;
    final filteredItems = [
      for (final item in fetched.items)
        if (allowedCourseIds.contains(item.courseId)) item,
    ];
    final filteredPartial = fetched.partialCourseIds.intersection(
      allowedCourseIds,
    );
    final filteredCompletionUnavailable = fetched.completionUnavailableCourseIds
        .intersection(allowedCourseIds);

    final dbReplaceEpoch = await tasks.getBrightspaceReplaceEpoch();
    final reconciledFolders = currentAccount.importFolders.reconcileWithEpoch(
      dbReplaceEpoch,
    );

    AppPreferences initialPrefs = AppPreferences.defaults;
    if (preferencesRepository != null) {
      try {
        initialPrefs = await preferencesRepository.load(forceRefresh: true);
      } catch (_) {
        initialPrefs = AppPreferences.defaults;
      }
    }

    await organization?.ensureItems(
      OrganizationKind.subject,
      currentAccount.selectedCourses.map((course) => course.name),
    );
    final counts = await tasks.syncBrightspaceCoursework(
      fetched.origin,
      filteredItems,
      now,
      importFolders: reconciledFolders,
      defaultTaskReminderMinutes: initialPrefs.defaultTaskReminderMinutes,
    );

    // Reconcile alarms under the shared reminders mutex (strictly after
    // brightspaceMutex to prevent lock inversion) and isolate failures so
    // alarm errors never roll back a committed coursework sync.
    try {
      final alarmLock = remindersMutex ?? sharedRemindersMutex;
      await alarmLock.synchronized(() async {
        final freshPrefs = preferencesRepository == null
            ? initialPrefs
            : await preferencesRepository.load(forceRefresh: true);
        final cancelledIds = <int>{
          ...counts.completedTaskIds,
          ...counts.cancelledReminderTaskIds,
        };
        for (final taskId in cancelledIds) {
          await reminders.cancelTaskReminder(taskId);
        }
        for (final taskId in counts.activeSyncedTaskIds.toSet()) {
          if (cancelledIds.contains(taskId)) continue;
          final freshTask = await tasks.getTask(taskId);
          if (freshTask == null || !freshPrefs.taskRemindersEnabled) {
            await reminders.cancelTaskReminder(taskId);
          } else {
            await reminders.syncTaskReminder(
              freshTask,
              defaultMinutesBefore: freshPrefs.defaultTaskReminderMinutes,
            );
          }
        }
      });
    } catch (_) {
      // Reminder scheduling failures must not fail a committed coursework sync;
      // foreground startup resyncAll will reconcile pending alarms.
    }

    final nextFolders =
        counts.resolvedImportFolders ??
        (reconciledFolders != currentAccount.importFolders
            ? reconciledFolders
            : null);
    if (nextFolders != null) {
      await brightspace.updateImportFoldersIfUnchanged(
        origin: snapshot.origin,
        userId: snapshot.userId,
        connectionToken: snapshot.connectionToken,
        expected: currentAccount.importFolders,
        updated: nextFolders.copyWith(replaceEpoch: dbReplaceEpoch),
        replaceEpoch: dbReplaceEpoch,
      );
    }

    await brightspace.recordSyncIfTokenMatches(
      now,
      origin: snapshot.origin,
      userId: snapshot.userId,
      connectionToken: snapshot.connectionToken,
    );

    return BrightspaceSyncOutcome(
      summary: BrightspaceSyncSummary(
        importedCount: counts.imported,
        updatedCount: counts.updated,
        unchangedCount: counts.unchanged,
        courseCount: currentAccount.selectedCourseIds.length,
        partialCourseCount: filteredPartial.length,
        completionUnavailableCourseCount: filteredCompletionUnavailable.length,
        syncedAt: now,
      ),
    );
  });
}

@pragma('vm:entry-point')
void brightspaceWorkmanagerDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    final api = BrightspaceApi();
    final database = AppDatabase(openDatabase());
    final reminders = LocalReminderScheduler();
    final prefsRepo = FilePreferencesRepository();
    try {
      final brightspace = BrightspaceRepository(
        api: api,
        storage: SecureBrightspaceStorage(),
        mutex: sharedBrightspaceMutex,
      );
      final tasks = DriftTaskRepository(database);
      final schedules = DriftScheduleRepository(database);
      final organization = DriftOrganizationRepository(database);
      await runBrightspaceCourseworkSync(
        brightspace: brightspace,
        tasks: tasks,
        reminders: reminders,
        organization: organization,
        syncScheduler: WorkmanagerBrightspaceSyncScheduler(),
        preferencesRepository: prefsRepo,
        remindersMutex: sharedRemindersMutex,
        shouldNotifyReconnect: () async {
          final prefs = await prefsRepo.load(forceRefresh: true);
          return prefs.reconnectNotificationsEnabled;
        },
        requireAutoSyncEnabled: true,
      );
      try {
        await LocalHomeWidgetUpdater().updateWidgets(
          tasks: await tasks.listTasks(),
          schedules: await schedules.listSchedules(),
          catalog: await organization.getCatalog(),
        );
      } catch (_) {
        // Widget refresh failures should not retry a completed coursework sync.
      }
      return true;
    } on BrightspaceException catch (error) {
      // Transient network issues can be retried by WorkManager; expired sessions
      // (already handled atomically inside runBrightspaceCourseworkSync) or
      // storage errors wait until the user opens the app and reconnects.
      return error.kind != BrightspaceFailure.network;
    } catch (_) {
      return false;
    } finally {
      await prefsRepo.close();
      api.close();
      await database.close();
    }
  });
}
