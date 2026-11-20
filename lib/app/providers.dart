import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database/app_database.dart';
import '../data/database/database_connection.dart';
import '../data/repositories/drift_task_repository.dart';
import '../data/repositories/task_repository.dart';
import '../data/repositories/drift_organization_repository.dart';
import '../data/repositories/organization_repository.dart';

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
