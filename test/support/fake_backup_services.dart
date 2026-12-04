import 'package:taskspace/data/repositories/backup_repository.dart';
import 'package:taskspace/data/services/backup_file_service.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_backup.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/task_organization.dart';

import 'memory_organization_repository.dart';
import 'memory_schedule_repository.dart';
import 'memory_task_repository.dart';

class MemoryBackupRepository implements BackupRepository {
  MemoryBackupRepository({
    required this.tasks,
    required this.organization,
    required this.schedules,
  });

  final MemoryTaskRepository tasks;
  final MemoryOrganizationRepository organization;
  final MemoryScheduleRepository schedules;
  bool failNextRestore = false;

  @override
  Future<PlannerBackup> exportBackup({DateTime? exportedAt}) async {
    final catalog = organization.catalog;
    return PlannerBackup(
      exportedAt: exportedAt ?? DateTime.now(),
      subjects: catalog.ofKind(OrganizationKind.subject),
      folders: catalog.ofKind(OrganizationKind.folder),
      labels: catalog.ofKind(OrganizationKind.label),
      tasks: [
        for (final task in tasks.records.values)
          BackupTaskRecord(
            id: task.id,
            title: task.title,
            notes: task.notes,
            dueAt: task.dueAt,
            doAt: task.doAt,
            priority: task.priority,
            isCompleted: task.isCompleted,
            createdAt: task.createdAt,
            updatedAt: task.updatedAt,
            completedAt: task.completedAt,
            subjectId: task.subjectId,
            folderId: task.folderId,
            labelIds: task.labelIds,
            reminderMinutesBefore: task.reminderMinutesBefore,
            repeat: task.repeat,
            repeatDay: task.repeatDay,
            brightspaceOrigin: task.brightspaceOrigin,
            brightspaceCourseId: task.brightspaceCourseId,
            brightspaceItemKind: task.brightspaceItemKind,
            brightspaceItemId: task.brightspaceItemId,
            brightspaceSyncedAt: task.brightspaceSyncedAt,
          ),
      ],
      schedules: [
        for (final entry in schedules.records.values)
          BackupScheduleRecord(
            id: entry.id,
            subjectId: entry.subjectId,
            dayOfWeek: entry.day.isoDay,
            startMinutes: entry.startMinutes,
            endMinutes: entry.endMinutes,
            location: entry.location,
            reminderMinutesBefore: entry.reminderMinutesBefore,
            createdAt: entry.createdAt,
            updatedAt: entry.updatedAt,
          ),
      ],
    );
  }

  @override
  Future<BackupRestoreResult> restoreBackup(
    PlannerBackup backup, {
    BackupRestoreMode mode = BackupRestoreMode.replace,
  }) async {
    if (failNextRestore) {
      failNextRestore = false;
      throw StateError('Simulated restore failure');
    }
    if (mode == BackupRestoreMode.merge) {
      return _merge(backup);
    }

    final preRestoreEpoch = tasks.brightspaceReplaceEpoch;
    final liveFolderNames = <int, String>{
      for (final folder in organization.catalog.ofKind(OrganizationKind.folder))
        folder.id: folder.name,
    };

    final allGroups = [...backup.subjects, ...backup.folders, ...backup.labels];
    organization.replaceAll(allGroups);

    final subjectNames = {
      for (final item in backup.subjects) item.id: item.name,
    };

    tasks.replaceAll([
      for (final item in backup.tasks)
        PlannerTask(
          id: item.id,
          title: item.title,
          notes: item.notes,
          dueAt: item.dueAt,
          doAt: item.doAt,
          priority: item.priority,
          isCompleted: item.isCompleted,
          createdAt: item.createdAt,
          updatedAt: item.updatedAt,
          completedAt: item.completedAt,
          subjectId: item.subjectId,
          folderId: item.folderId,
          labelIds: item.labelIds,
          reminderMinutesBefore: item.reminderMinutesBefore,
          repeat: item.repeat,
          repeatDay: item.repeatDay,
          brightspaceOrigin: item.brightspaceOrigin,
          brightspaceCourseId: item.brightspaceCourseId,
          brightspaceItemKind: item.brightspaceItemKind,
          brightspaceItemId: item.brightspaceItemId,
          brightspaceSyncedAt: item.brightspaceSyncedAt,
        ),
    ]);

    schedules.replaceAll([
      for (final entry in backup.schedules)
        ClassScheduleEntry(
          id: entry.id,
          subjectId: entry.subjectId,
          subjectName: subjectNames[entry.subjectId] ?? '',
          day: Weekday.fromIso(entry.dayOfWeek),
          startMinutes: entry.startMinutes,
          endMinutes: entry.endMinutes,
          location: entry.location,
          reminderMinutesBefore: entry.reminderMinutesBefore,
          createdAt: entry.createdAt,
          updatedAt: entry.updatedAt,
        ),
    ]);

    final newReplaceEpoch = preRestoreEpoch + 1;
    tasks.brightspaceReplaceEpoch = newReplaceEpoch;

    return BackupRestoreResult(
      taskCount: backup.tasks.length,
      scheduleCount: backup.schedules.length,
      groupCount: backup.groupCount,
      preRestoreEpoch: preRestoreEpoch,
      liveFolderNames: Map<int, String>.unmodifiable(liveFolderNames),
      newReplaceEpoch: newReplaceEpoch,
    );
  }

  Future<BackupRestoreResult> _merge(PlannerBackup backup) async {
    final catalog = organization.catalog;
    var addedGroups = 0;

    Future<Map<int, int>> mergeKind(
      OrganizationKind kind,
      List<OrganizationItem> items,
    ) async {
      final byName = {
        for (final existing in catalog.ofKind(kind))
          existing.name.trim().toLowerCase(): existing.id,
      };
      final map = <int, int>{};
      for (final item in items) {
        final key = item.name.trim().toLowerCase();
        final existing = byName[key];
        if (existing != null) {
          map[item.id] = existing;
        } else {
          final created = await organization.create(kind, item.name);
          byName[key] = created;
          map[item.id] = created;
          addedGroups++;
        }
      }
      return map;
    }

    final subjectMap = await mergeKind(
      OrganizationKind.subject,
      backup.subjects,
    );
    final folderMap = await mergeKind(OrganizationKind.folder, backup.folders);
    final labelMap = await mergeKind(OrganizationKind.label, backup.labels);

    final existingTasks = tasks.records.values.toList();
    final bsKeys = <(String, String, BrightspaceItemKind, String)>{
      for (final row in existingTasks)
        if (row.isBrightspaceImported)
          (
            row.brightspaceOrigin!,
            row.brightspaceCourseId!,
            row.brightspaceItemKind!,
            row.brightspaceItemId!,
          ),
    };
    final manualKeys = <(String, DateTime?, DateTime?, int?)>{
      for (final row in existingTasks)
        if (!row.isBrightspaceImported)
          (row.title.trim().toLowerCase(), row.dueAt, row.doAt, row.subjectId),
    };

    var nextTaskId = existingTasks.fold<int>(
      0,
      (max, item) => item.id > max ? item.id : max,
    );
    final mergedTasks = List<PlannerTask>.from(existingTasks);
    var addedTasks = 0;
    for (final item in backup.tasks) {
      final mappedSubjectId = item.subjectId == null
          ? null
          : subjectMap[item.subjectId!];
      final mappedFolderId = item.folderId == null
          ? null
          : folderMap[item.folderId!];
      final hasBs =
          item.brightspaceOrigin != null &&
          item.brightspaceCourseId != null &&
          item.brightspaceItemKind != null &&
          item.brightspaceItemId != null;
      if (hasBs) {
        final key = (
          item.brightspaceOrigin!,
          item.brightspaceCourseId!,
          item.brightspaceItemKind!,
          item.brightspaceItemId!,
        );
        if (!bsKeys.add(key)) continue;
      } else {
        final key = (
          item.title.trim().toLowerCase(),
          item.dueAt,
          item.doAt,
          mappedSubjectId,
        );
        if (!manualKeys.add(key)) continue;
      }
      nextTaskId++;
      mergedTasks.add(
        PlannerTask(
          id: nextTaskId,
          title: item.title,
          notes: item.notes,
          dueAt: item.dueAt,
          doAt: item.doAt,
          priority: item.priority,
          isCompleted: item.isCompleted,
          createdAt: item.createdAt,
          updatedAt: item.updatedAt,
          completedAt: item.completedAt,
          subjectId: mappedSubjectId,
          folderId: mappedFolderId,
          labelIds: [
            for (final labelId in item.labelIds)
              if (labelMap[labelId] != null) labelMap[labelId]!,
          ],
          reminderMinutesBefore: item.reminderMinutesBefore,
          repeat: item.repeat,
          repeatDay: item.repeatDay,
          brightspaceOrigin: item.brightspaceOrigin,
          brightspaceCourseId: item.brightspaceCourseId,
          brightspaceItemKind: item.brightspaceItemKind,
          brightspaceItemId: item.brightspaceItemId,
          brightspaceSyncedAt: item.brightspaceSyncedAt,
        ),
      );
      addedTasks++;
    }
    tasks.replaceAll(mergedTasks);

    final updatedCatalog = organization.catalog;
    final existingSchedules = schedules.records.values.toList();
    final scheduleKeys = <(int, int, int, int)>{
      for (final row in existingSchedules)
        (row.subjectId, row.day.isoDay, row.startMinutes, row.endMinutes),
    };
    var nextScheduleId = existingSchedules.fold<int>(
      0,
      (max, item) => item.id > max ? item.id : max,
    );
    final mergedSchedules = List<ClassScheduleEntry>.from(existingSchedules);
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
      if (!scheduleKeys.add(key)) continue;
      nextScheduleId++;
      mergedSchedules.add(
        ClassScheduleEntry(
          id: nextScheduleId,
          subjectId: mappedSubjectId,
          subjectName:
              updatedCatalog.nameOf(
                OrganizationKind.subject,
                mappedSubjectId,
              ) ??
              '',
          day: Weekday.fromIso(entry.dayOfWeek),
          startMinutes: entry.startMinutes,
          endMinutes: entry.endMinutes,
          location: entry.location,
          reminderMinutesBefore: entry.reminderMinutesBefore,
          createdAt: entry.createdAt,
          updatedAt: entry.updatedAt,
        ),
      );
      addedSchedules++;
    }
    schedules.replaceAll(mergedSchedules);

    return BackupRestoreResult(
      taskCount: addedTasks,
      scheduleCount: addedSchedules,
      groupCount: addedGroups,
    );
  }
}

class FakeBackupFileService implements BackupFileService {
  String? savedFileName;
  String? savedContent;
  bool nextSaveResult = true;
  Object? saveError;

  String? nextPickContent;
  Object? pickError;

  @override
  Future<bool> saveBackupFile({
    required String suggestedName,
    required String content,
  }) async {
    if (saveError != null) throw saveError!;
    savedFileName = suggestedName;
    savedContent = content;
    return nextSaveResult;
  }

  @override
  Future<String?> pickBackupFile() async {
    if (pickError != null) throw pickError!;
    return nextPickContent;
  }
}
