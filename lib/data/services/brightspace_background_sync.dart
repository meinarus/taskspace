import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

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
  DateTime Function()? clock,
  bool requireAutoSyncEnabled = false,
  Duration? minInterval,
}) async {
  final account = await brightspace.readAccount();
  if (account == null) {
    throw const BrightspaceException(BrightspaceFailure.expired);
  }
  if (requireAutoSyncEnabled && !account.autoSyncEnabled) {
    return const BrightspaceSyncOutcome();
  }
  if (account.needsReconnect || account.selectedCourseIds.isEmpty) {
    return const BrightspaceSyncOutcome();
  }
  final now = (clock ?? DateTime.now)();
  if (minInterval != null &&
      account.lastSyncedAt != null &&
      now.difference(account.lastSyncedAt!) < minInterval) {
    return const BrightspaceSyncOutcome();
  }

  final fetched = await brightspace.fetchSelectedCoursework();
  await organization?.ensureItems(
    OrganizationKind.subject,
    account.selectedCourses.map((course) => course.name),
  );
  final counts = await tasks.syncBrightspaceCoursework(
    fetched.origin,
    fetched.items,
    now,
  );
  for (final taskId in counts.completedTaskIds) {
    await reminders.cancelTaskReminder(taskId);
  }
  await brightspace.recordSync(now);
  return BrightspaceSyncOutcome(
    summary: BrightspaceSyncSummary(
      importedCount: counts.imported,
      updatedCount: counts.updated,
      unchangedCount: counts.unchanged,
      courseCount: account.selectedCourseIds.length,
      partialCourseCount: fetched.partialCourseIds.length,
      completionUnavailableCourseCount:
          fetched.completionUnavailableCourseIds.length,
      syncedAt: now,
    ),
  );
}

@pragma('vm:entry-point')
void brightspaceWorkmanagerDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    final api = BrightspaceApi();
    final database = AppDatabase(openDatabase());
    final reminders = LocalReminderScheduler();
    try {
      final brightspace = BrightspaceRepository(
        api: api,
        storage: SecureBrightspaceStorage(),
      );
      final tasks = DriftTaskRepository(database);
      final schedules = DriftScheduleRepository(database);
      final organization = DriftOrganizationRepository(database);
      await runBrightspaceCourseworkSync(
        brightspace: brightspace,
        tasks: tasks,
        reminders: reminders,
        organization: organization,
        requireAutoSyncEnabled: true,
      );
      try {
        await LocalHomeWidgetUpdater().updateWidgets(
          tasks: await tasks.watchTasks().first,
          schedules: await schedules.watchSchedules().first,
          catalog: await organization.watchCatalog().first,
        );
      } catch (_) {
        // Widget refresh failures should not retry a completed coursework sync.
      }
      return true;
    } on BrightspaceException catch (error) {
      if (error.kind == BrightspaceFailure.expired) {
        final prefsRepo = FilePreferencesRepository();
        try {
          final prefs = await prefsRepo.load();
          if (prefs.reconnectNotificationsEnabled) {
            await reminders.showBrightspaceReconnectNotification();
          }
        } catch (_) {
          // Ignore notification errors in background isolate.
        } finally {
          await prefsRepo.close();
        }
        await WorkmanagerBrightspaceSyncScheduler().cancel();
      }
      // Transient network issues can be retried by WorkManager; expired sessions
      // or storage errors wait until the user opens the app and reconnects.
      return error.kind != BrightspaceFailure.network;
    } catch (_) {
      return false;
    } finally {
      api.close();
      await database.close();
    }
  });
}
