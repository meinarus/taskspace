import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database/app_database.dart';
import '../data/database/database_connection.dart';
import '../data/repositories/backup_repository.dart';
import '../data/repositories/brightspace_repository.dart';
import '../data/repositories/drift_organization_repository.dart';
import '../data/repositories/drift_schedule_repository.dart';
import '../data/repositories/drift_task_repository.dart';
import '../data/repositories/organization_repository.dart';
import '../data/repositories/preferences_repository.dart';
import '../data/repositories/schedule_repository.dart';
import '../data/repositories/task_repository.dart';
import '../data/services/backup_file_service.dart';
import '../data/services/brightspace_api.dart';
import '../data/services/brightspace_browser_session.dart';
import '../data/services/brightspace_storage.dart';
import '../data/services/brightspace_sync_scheduler.dart';
import '../data/services/home_widget_updater.dart';
import '../data/services/reminder_scheduler.dart';
import '../data/services/taskspace_mutex.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase(openDatabase());
  ref.onDispose(() => unawaited(database.close()));
  return database;
});

final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  return DriftTaskRepository(ref.watch(databaseProvider));
});

final organizationRepositoryProvider = Provider<OrganizationRepository>((ref) {
  return DriftOrganizationRepository(ref.watch(databaseProvider));
});

final scheduleRepositoryProvider = Provider<ScheduleRepository>((ref) {
  return DriftScheduleRepository(ref.watch(databaseProvider));
});

final brightspaceMutexProvider = Provider<TaskspaceMutex>(
  (ref) => sharedBrightspaceMutex,
);

final remindersMutexProvider = Provider<TaskspaceMutex>(
  (ref) => sharedRemindersMutex,
);

final brightspaceRepositoryProvider = Provider<BrightspaceRepository>((ref) {
  final api = BrightspaceApi();
  ref.onDispose(api.close);
  return BrightspaceRepository(
    api: api,
    storage: SecureBrightspaceStorage(),
    mutex: ref.watch(brightspaceMutexProvider),
  );
});

final brightspaceBrowserSessionProvider = Provider<BrightspaceBrowserSession>(
  (ref) => AndroidBrightspaceBrowserSession(),
);

final brightspaceSyncSchedulerProvider = Provider<BrightspaceSyncScheduler>(
  (ref) => WorkmanagerBrightspaceSyncScheduler(),
);

final reminderSchedulerProvider = Provider<ReminderScheduler>(
  (ref) => LocalReminderScheduler(),
);

final homeWidgetUpdaterProvider = Provider<HomeWidgetUpdater>(
  (ref) => LocalHomeWidgetUpdater(),
);

final backupRepositoryProvider = Provider<BackupRepository>((ref) {
  return DriftBackupRepository(ref.watch(databaseProvider));
});

final backupFileServiceProvider = Provider<BackupFileService>(
  (ref) => AndroidBackupFileService(),
);

final preferencesRepositoryProvider = Provider<PreferencesRepository>((ref) {
  final repository = FilePreferencesRepository();
  ref.onDispose(() => unawaited(repository.close()));
  return repository;
});
