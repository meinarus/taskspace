import 'package:drift/drift.dart';

import '../../domain/models/brightspace_coursework.dart';
import '../../domain/models/planner_backup.dart';
import '../../domain/models/task_organization.dart';
import '../database/app_database.dart';

abstract class BackupRepository {
  Future<PlannerBackup> exportBackup({DateTime? exportedAt});

  Future<BackupRestoreResult> restoreBackup(
    PlannerBackup backup, {
    BackupRestoreMode mode = BackupRestoreMode.replace,
  });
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
              doAt: row.doAt,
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
  Future<BackupRestoreResult> restoreBackup(
    PlannerBackup backup, {
    BackupRestoreMode mode = BackupRestoreMode.replace,
  }) {
    if (mode == BackupRestoreMode.merge) {
      return _mergeBackup(backup);
    }
    return _replaceBackup(backup);
  }

  Future<BackupRestoreResult> _replaceBackup(PlannerBackup backup) {
    return _database.transaction(() async {
      final preRestoreEpoch = await _database.getBrightspaceReplaceEpoch();
      final existingFolders = await _database.select(_database.folders).get();
      final liveFolderNames = <int, String>{
        for (final row in existingFolders) row.id: row.name,
      };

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
                doAt: Value(task.doAt),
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

      final newReplaceEpoch = await _database
          .incrementBrightspaceReplaceEpoch();

      return BackupRestoreResult(
        taskCount: backup.tasks.length,
        scheduleCount: backup.schedules.length,
        groupCount: backup.groupCount,
        preRestoreEpoch: preRestoreEpoch,
        liveFolderNames: Map<int, String>.unmodifiable(liveFolderNames),
        newReplaceEpoch: newReplaceEpoch,
      );
    });
  }

  Future<BackupRestoreResult> _mergeBackup(PlannerBackup backup) {
    return _database.transaction(() async {
      final existingSubjects = await _database.select(_database.subjects).get();
      final existingFolders = await _database.select(_database.folders).get();
      final existingLabels = await _database.select(_database.labels).get();
      final existingTasks = await _database.select(_database.tasks).get();
      final existingSchedules = await _database
          .select(_database.classSchedules)
          .get();

      final subjectsByName = {
        for (final row in existingSubjects)
          row.name.trim().toLowerCase(): row.id,
      };
      final foldersByName = {
        for (final row in existingFolders)
          row.name.trim().toLowerCase(): row.id,
      };
      final labelsByName = {
        for (final row in existingLabels) row.name.trim().toLowerCase(): row.id,
      };

      var addedGroups = 0;
      final subjectMap = <int, int>{};
      for (final item in backup.subjects) {
        final key = item.name.trim().toLowerCase();
        final existing = subjectsByName[key];
        if (existing != null) {
          subjectMap[item.id] = existing;
        } else {
          final id = await _database
              .into(_database.subjects)
              .insert(SubjectsCompanion.insert(name: item.name));
          subjectsByName[key] = id;
          subjectMap[item.id] = id;
          addedGroups++;
        }
      }

      final folderMap = <int, int>{};
      for (final item in backup.folders) {
        final key = item.name.trim().toLowerCase();
        final existing = foldersByName[key];
        if (existing != null) {
          folderMap[item.id] = existing;
        } else {
          final id = await _database
              .into(_database.folders)
              .insert(FoldersCompanion.insert(name: item.name));
          foldersByName[key] = id;
          folderMap[item.id] = id;
          addedGroups++;
        }
      }

      final labelMap = <int, int>{};
      for (final item in backup.labels) {
        final key = item.name.trim().toLowerCase();
        final existing = labelsByName[key];
        if (existing != null) {
          labelMap[item.id] = existing;
        } else {
          final id = await _database
              .into(_database.labels)
              .insert(LabelsCompanion.insert(name: item.name));
          labelsByName[key] = id;
          labelMap[item.id] = id;
          addedGroups++;
        }
      }

      final existingBrightspaceKeys =
          <(String, String, BrightspaceItemKind, String)>{
            for (final row in existingTasks)
              if (row.brightspaceOrigin != null &&
                  row.brightspaceCourseId != null &&
                  row.brightspaceItemKind != null &&
                  row.brightspaceItemId != null)
                (
                  row.brightspaceOrigin!,
                  row.brightspaceCourseId!,
                  row.brightspaceItemKind!,
                  row.brightspaceItemId!,
                ),
          };
      final existingManualKeys = <(String, DateTime?, DateTime?, int?)>{
        for (final row in existingTasks)
          if (row.brightspaceOrigin == null)
            (
              row.title.trim().toLowerCase(),
              row.dueAt,
              row.doAt,
              row.subjectId,
            ),
      };

      var addedTasks = 0;
      for (final task in backup.tasks) {
        final mappedSubjectId = task.subjectId == null
            ? null
            : subjectMap[task.subjectId!];
        final mappedFolderId = task.folderId == null
            ? null
            : folderMap[task.folderId!];
        final hasBs =
            task.brightspaceOrigin != null &&
            task.brightspaceCourseId != null &&
            task.brightspaceItemKind != null &&
            task.brightspaceItemId != null;
        if (hasBs) {
          final key = (
            task.brightspaceOrigin!,
            task.brightspaceCourseId!,
            task.brightspaceItemKind!,
            task.brightspaceItemId!,
          );
          if (!existingBrightspaceKeys.add(key)) continue;
        } else {
          final key = (
            task.title.trim().toLowerCase(),
            task.dueAt,
            task.doAt,
            mappedSubjectId,
          );
          if (!existingManualKeys.add(key)) continue;
        }

        final newId = await _database
            .into(_database.tasks)
            .insert(
              TasksCompanion.insert(
                title: task.title,
                notes: Value(task.notes),
                dueAt: Value(task.dueAt),
                doAt: Value(task.doAt),
                priority: task.priority,
                isCompleted: Value(task.isCompleted),
                createdAt: task.createdAt,
                updatedAt: task.updatedAt,
                completedAt: Value(task.completedAt),
                subjectId: Value(mappedSubjectId),
                folderId: Value(mappedFolderId),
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
            );
        final mappedLabels = {
          for (final labelId in task.labelIds)
            if (labelMap[labelId] != null) labelMap[labelId]!,
        };
        if (mappedLabels.isNotEmpty) {
          await _database.batch((batch) {
            batch.insertAll(_database.taskLabels, [
              for (final labelId in mappedLabels)
                TaskLabelsCompanion.insert(taskId: newId, labelId: labelId),
            ]);
          });
        }
        addedTasks++;
      }

      final existingScheduleKeys = <(int, int, int, int)>{
        for (final row in existingSchedules)
          (row.subjectId, row.dayOfWeek, row.startMinutes, row.endMinutes),
      };
      var addedSchedules = 0;
      for (final entry in backup.schedules) {
        final mappedSubjectId = subjectMap[entry.subjectId];
        if (mappedSubjectId == null) continue;
        final key = (
          mappedSubjectId,
          entry.dayOfWeek,
          entry.startMinutes,
          entry.endMinutes,
        );
        if (!existingScheduleKeys.add(key)) continue;
        await _database
            .into(_database.classSchedules)
            .insert(
              ClassSchedulesCompanion.insert(
                subjectId: mappedSubjectId,
                dayOfWeek: entry.dayOfWeek,
                startMinutes: entry.startMinutes,
                endMinutes: entry.endMinutes,
                location: Value(entry.location),
                reminderMinutesBefore: Value(entry.reminderMinutesBefore),
                createdAt: entry.createdAt,
                updatedAt: entry.updatedAt,
              ),
            );
        addedSchedules++;
      }

      return BackupRestoreResult(
        taskCount: addedTasks,
        scheduleCount: addedSchedules,
        groupCount: addedGroups,
      );
    });
  }
}
