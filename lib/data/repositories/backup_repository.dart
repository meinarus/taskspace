import 'package:drift/drift.dart';

import '../../domain/models/planner_backup.dart';
import '../../domain/models/task_organization.dart';
import '../database/app_database.dart';

abstract class BackupRepository {
  Future<PlannerBackup> exportBackup({DateTime? exportedAt});

  Future<BackupRestoreResult> restoreBackup(PlannerBackup backup);
}

class DriftBackupRepository implements BackupRepository {
  DriftBackupRepository(this._database);

  final AppDatabase _database;

  @override
  Future<PlannerBackup> exportBackup({DateTime? exportedAt}) {
    return _database.transaction(() async {
      final subjects = await (_database.select(
        _database.subjects,
      )..orderBy([(table) => OrderingTerm.asc(table.id)])).get();
      final folders = await (_database.select(
        _database.folders,
      )..orderBy([(table) => OrderingTerm.asc(table.id)])).get();
      final labels = await (_database.select(
        _database.labels,
      )..orderBy([(table) => OrderingTerm.asc(table.id)])).get();
      final taskRows = await (_database.select(
        _database.tasks,
      )..orderBy([(table) => OrderingTerm.asc(table.id)])).get();
      final taskLabelRows =
          await (_database.select(_database.taskLabels)..orderBy([
                (table) => OrderingTerm.asc(table.taskId),
                (table) => OrderingTerm.asc(table.labelId),
              ]))
              .get();
      final scheduleRows = await (_database.select(
        _database.classSchedules,
      )..orderBy([(table) => OrderingTerm.asc(table.id)])).get();

      final labelsByTask = <int, List<int>>{};
      for (final link in taskLabelRows) {
        (labelsByTask[link.taskId] ??= []).add(link.labelId);
      }

      return PlannerBackup(
        exportedAt: exportedAt ?? DateTime.now(),
        subjects: [
          for (final row in subjects)
            OrganizationItem(
              id: row.id,
              name: row.name,
              kind: OrganizationKind.subject,
            ),
        ],
        folders: [
          for (final row in folders)
            OrganizationItem(
              id: row.id,
              name: row.name,
              kind: OrganizationKind.folder,
            ),
        ],
        labels: [
          for (final row in labels)
            OrganizationItem(
              id: row.id,
              name: row.name,
              kind: OrganizationKind.label,
            ),
        ],
        tasks: [
          for (final row in taskRows)
            BackupTaskRecord(
              id: row.id,
              title: row.title,
              notes: row.notes,
              dueAt: row.dueAt,
              priority: row.priority,
              isCompleted: row.isCompleted,
              createdAt: row.createdAt,
              updatedAt: row.updatedAt,
              completedAt: row.completedAt,
              subjectId: row.subjectId,
              folderId: row.folderId,
              labelIds: List.unmodifiable(labelsByTask[row.id] ?? const []),
              reminderMinutesBefore: row.reminderMinutesBefore,
              repeat: row.repeat,
              repeatDay: row.repeatDay,
              brightspaceOrigin: row.brightspaceOrigin,
              brightspaceCourseId: row.brightspaceCourseId,
              brightspaceItemKind: row.brightspaceItemKind,
              brightspaceItemId: row.brightspaceItemId,
              brightspaceSyncedAt: row.brightspaceSyncedAt,
              brightspaceSourceNotes: row.brightspaceSourceNotes,
            ),
        ],
        schedules: [
          for (final row in scheduleRows)
            BackupScheduleRecord(
              id: row.id,
              subjectId: row.subjectId,
              dayOfWeek: row.dayOfWeek,
              startMinutes: row.startMinutes,
              endMinutes: row.endMinutes,
              location: row.location,
              reminderMinutesBefore: row.reminderMinutesBefore,
              createdAt: row.createdAt,
              updatedAt: row.updatedAt,
            ),
        ],
      );
    });
  }

  @override
  Future<BackupRestoreResult> restoreBackup(PlannerBackup backup) {
    return _database.transaction(() async {
      await _database.delete(_database.taskLabels).go();
      await _database.delete(_database.classSchedules).go();
      await _database.delete(_database.tasks).go();
      await _database.delete(_database.subjects).go();
      await _database.delete(_database.folders).go();
      await _database.delete(_database.labels).go();

      if (backup.subjects.isNotEmpty) {
        await _database.batch((batch) {
          batch.insertAll(_database.subjects, [
            for (final item in backup.subjects)
              SubjectsCompanion.insert(id: Value(item.id), name: item.name),
          ]);
        });
      }
      if (backup.folders.isNotEmpty) {
        await _database.batch((batch) {
          batch.insertAll(_database.folders, [
            for (final item in backup.folders)
              FoldersCompanion.insert(id: Value(item.id), name: item.name),
          ]);
        });
      }
      if (backup.labels.isNotEmpty) {
        await _database.batch((batch) {
          batch.insertAll(_database.labels, [
            for (final item in backup.labels)
              LabelsCompanion.insert(id: Value(item.id), name: item.name),
          ]);
        });
      }

      if (backup.tasks.isNotEmpty) {
        await _database.batch((batch) {
          batch.insertAll(_database.tasks, [
            for (final task in backup.tasks)
              TasksCompanion.insert(
                id: Value(task.id),
                title: task.title,
                notes: Value(task.notes),
                dueAt: Value(task.dueAt),
                priority: task.priority,
                isCompleted: Value(task.isCompleted),
                createdAt: task.createdAt,
                updatedAt: task.updatedAt,
                completedAt: Value(task.completedAt),
                subjectId: Value(task.subjectId),
                folderId: Value(task.folderId),
                reminderMinutesBefore: Value(task.reminderMinutesBefore),
                repeat: Value(task.repeat),
                repeatDay: Value(task.repeatDay),
                brightspaceOrigin: Value(task.brightspaceOrigin),
                brightspaceCourseId: Value(task.brightspaceCourseId),
                brightspaceItemKind: Value(task.brightspaceItemKind),
                brightspaceItemId: Value(task.brightspaceItemId),
                brightspaceSyncedAt: Value(task.brightspaceSyncedAt),
                brightspaceSourceNotes: Value(task.brightspaceSourceNotes),
              ),
          ]);
        });
      }

      final taskLabelLinks = [
        for (final task in backup.tasks)
          for (final labelId in task.labelIds)
            TaskLabelsCompanion.insert(taskId: task.id, labelId: labelId),
      ];
      if (taskLabelLinks.isNotEmpty) {
        await _database.batch((batch) {
          batch.insertAll(_database.taskLabels, taskLabelLinks);
        });
      }

      if (backup.schedules.isNotEmpty) {
        await _database.batch((batch) {
          batch.insertAll(_database.classSchedules, [
            for (final entry in backup.schedules)
              ClassSchedulesCompanion.insert(
                id: Value(entry.id),
                subjectId: entry.subjectId,
                dayOfWeek: entry.dayOfWeek,
                startMinutes: entry.startMinutes,
                endMinutes: entry.endMinutes,
                location: Value(entry.location),
                reminderMinutesBefore: Value(entry.reminderMinutesBefore),
                createdAt: entry.createdAt,
                updatedAt: entry.updatedAt,
              ),
          ]);
        });
      }

      return BackupRestoreResult(
        taskCount: backup.tasks.length,
        scheduleCount: backup.schedules.length,
        groupCount: backup.groupCount,
      );
    });
  }
}
