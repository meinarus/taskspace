import 'package:taskspace/data/repositories/backup_repository.dart';
import 'package:taskspace/data/services/backup_file_service.dart';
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
  Future<BackupRestoreResult> restoreBackup(PlannerBackup backup) async {
    if (failNextRestore) {
      failNextRestore = false;
      throw StateError('Simulated restore failure');
    }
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

    return BackupRestoreResult(
      taskCount: backup.tasks.length,
      scheduleCount: backup.schedules.length,
      groupCount: backup.groupCount,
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
