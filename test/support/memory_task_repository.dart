import 'dart:async';

import 'package:taskspace/data/repositories/task_repository.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/reminder.dart';
import 'package:taskspace/domain/models/task_organization.dart';

import 'memory_organization_repository.dart';

class MemoryTaskRepository implements TaskRepository {
  MemoryTaskRepository({this.organization});

  final MemoryOrganizationRepository? organization;
  final records = <int, PlannerTask>{};
  final _brightspaceSourceNotes = <int, String>{};
  final _changes = StreamController<List<PlannerTask>>.broadcast();
  int _nextId = 1;
  int brightspaceReplaceEpoch = 0;
  bool failWrites = false;

  @override
  Stream<List<PlannerTask>> watchTasks() => Stream.multi((controller) {
    controller.add(records.values.toList());
    final subscription = _changes.stream.listen(controller.add);
    controller.onCancel = subscription.cancel;
  });

  @override
  Future<List<PlannerTask>> listTasks() async => records.values.toList();

  @override
  Future<PlannerTask?> getTask(int id) async => records[id];

  @override
  Future<int> createTask(TaskDraft draft) async {
    _checkWrite();
    final reminderError = validateReminderMinutes(draft.reminderMinutesBefore);
    if (reminderError != null) throw ArgumentError(reminderError);
    if (draft.repeat != null && draft.dueAt == null) {
      throw ArgumentError('A repeating task needs a deadline.');
    }
    final id = _nextId++;
    _save(id, draft, false, null);
    return id;
  }

  @override
  Future<void> updateTask(int id, TaskDraft draft) async {
    _checkWrite();
    final reminderError = validateReminderMinutes(draft.reminderMinutesBefore);
    if (reminderError != null) throw ArgumentError(reminderError);
    final previous = records[id]!;
    if (draft.repeat != null &&
        (draft.dueAt == null ||
            previous.isCompleted ||
            previous.isBrightspaceImported)) {
      throw ArgumentError(
        'Only pending manual tasks with a deadline can repeat.',
      );
    }
    _save(id, draft, previous.isCompleted, previous.completedAt);
  }

  @override
  Future<void> deleteTask(int id) async {
    _checkWrite();
    records.remove(id);
    _brightspaceSourceNotes.remove(id);
    _changes.add(records.values.toList());
  }

  @override
  Future<int?> setCompleted(int id, bool completed) async {
    _checkWrite();
    final previous = records[id]!;
    if (previous.isCompleted == completed) return null;
    final now = DateTime.now();
    _save(
      id,
      TaskDraft(
        title: previous.title,
        notes: previous.notes,
        dueAt: previous.dueAt,
        doAt: previous.doAt,
        priority: previous.priority,
        subjectId: previous.subjectId,
        folderId: previous.folderId,
        labelIds: previous.labelIds,
        reminderMinutesBefore: previous.reminderMinutesBefore,
      ),
      completed,
      completed ? now : null,
    );
    final repeat = previous.repeat;
    final dueAt = previous.dueAt;
    if (!completed || repeat == null || dueAt == null) return null;
    final nextDueAt = repeat.nextDeadline(
      dueAt,
      now,
      monthlyDay: previous.repeatDay,
    );
    final nextDoAt = previous.doAt?.add(nextDueAt.difference(dueAt));
    final nextId = _nextId++;
    _save(
      nextId,
      TaskDraft(
        title: previous.title,
        notes: previous.notes,
        dueAt: nextDueAt,
        doAt: nextDoAt,
        priority: previous.priority,
        subjectId: previous.subjectId,
        folderId: previous.folderId,
        labelIds: previous.labelIds,
        reminderMinutesBefore: previous.reminderMinutesBefore,
        repeat: repeat,
      ),
      false,
      null,
      repeatDay: previous.repeatDay,
    );
    return nextId;
  }

  @override
  Future<int> getBrightspaceReplaceEpoch() async => brightspaceReplaceEpoch;

  @override
  Future<BrightspaceCourseworkChanges> syncBrightspaceCoursework(
    String origin,
    List<BrightspaceCourseworkItem> items,
    DateTime syncedAt, {
    BrightspaceImportFolders? importFolders,
    int? defaultTaskReminderMinutes,
  }) async {
    _checkWrite();
    final existingByKey = <(String, BrightspaceItemKind, String), PlannerTask>{
      for (final task in records.values)
        if (task.brightspaceOrigin == origin &&
            task.brightspaceCourseId != null &&
            task.brightspaceItemKind != null &&
            task.brightspaceItemId != null)
          (
            task.brightspaceCourseId!,
            task.brightspaceItemKind!,
            task.brightspaceItemId!,
          ): task,
    };
    var workingImportFolders = importFolders;
    var importFoldersChanged = false;
    final seenKeys = <(String, BrightspaceItemKind, String)>{};
    final completedTaskIds = <int>[];
    final activeSyncedTaskIds = <int>[];
    final cancelledReminderTaskIds = <int>[];
    var imported = 0;
    var updated = 0;
    var unchanged = 0;

    Future<int?> resolveNewItemFolderId(BrightspaceItemKind kind) async {
      final routing = workingImportFolders;
      if (routing == null ||
          routing.mode == BrightspaceImportFolderMode.inbox) {
        return null;
      }
      final destination = routing.destinationFor(kind);
      final org = organization;
      switch (destination.target) {
        case BrightspaceFolderTargetKind.inbox:
          return null;
        case BrightspaceFolderTargetKind.folder:
          final id = destination.folderId;
          if (id == null) return null;
          if (org == null) return id;
          final liveName = org.catalog.nameOf(OrganizationKind.folder, id);
          if (liveName == null) return null;
          if (liveName != destination.folderName) {
            workingImportFolders = routing.withDestination(
              kind,
              BrightspaceFolderDestination.folder(id: id, name: liveName),
            );
            importFoldersChanged = true;
          }
          return id;
        case BrightspaceFolderTargetKind.autoDefault:
          if (org == null) return null;
          final fallbackName = kind == BrightspaceItemKind.quiz
              ? BrightspaceImportFolders.defaultQuizFolderName
              : BrightspaceImportFolders.defaultAssignmentFolderName;
          final rawName = destination.folderName?.trim() ?? '';
          final desiredName = rawName.isEmpty ? fallbackName : rawName;
          final lowerName = desiredName.toLowerCase();
          OrganizationItem? match;
          for (final folder in org.catalog.ofKind(OrganizationKind.folder)) {
            if (folder.name.trim().toLowerCase() == lowerName) {
              match = folder;
              break;
            }
          }
          final int folderId;
          final String folderName;
          if (match != null) {
            folderId = match.id;
            folderName = match.name;
          } else {
            folderId = await org.create(OrganizationKind.folder, desiredName);
            folderName = desiredName;
          }
          workingImportFolders = routing.withDestination(
            kind,
            BrightspaceFolderDestination.folder(id: folderId, name: folderName),
          );
          importFoldersChanged = true;
          return folderId;
      }
    }

    for (final item in items) {
      final title = item.title.trim();
      if (title.isEmpty) continue;
      final key = (item.courseId, item.kind, item.itemId);
      if (!seenKeys.add(key)) continue;

      final notes = item.notes.trim();
      final dueAt = item.dueAt?.toLocal();
      final completedAt = item.completedAt?.toLocal();
      final existing = existingByKey[key];
      if (existing == null) {
        final targetFolderId = await resolveNewItemFolderId(item.kind);
        int? initialReminderMinutes;
        if (completedAt == null &&
            dueAt != null &&
            dueAt.isAfter(syncedAt) &&
            defaultTaskReminderMinutes != null &&
            !dueAt
                .subtract(Duration(minutes: defaultTaskReminderMinutes))
                .isAfter(syncedAt)) {
          initialReminderMinutes = 0;
        }
        final id = _nextId++;
        _brightspaceSourceNotes[id] = notes;
        records[id] = PlannerTask(
          id: id,
          title: title,
          notes: notes,
          dueAt: dueAt,
          priority: TaskPriority.medium,
          isCompleted: completedAt != null,
          createdAt: syncedAt,
          updatedAt: syncedAt,
          completedAt: completedAt,
          folderId: targetFolderId,
          reminderMinutesBefore: initialReminderMinutes,
          brightspaceOrigin: origin,
          brightspaceCourseId: item.courseId,
          brightspaceItemKind: item.kind,
          brightspaceItemId: item.itemId,
          brightspaceSyncedAt: syncedAt,
        );
        if (completedAt == null && dueAt != null) {
          activeSyncedTaskIds.add(id);
        }
        imported++;
      } else {
        final nextNotes = existing.notes == _brightspaceSourceNotes[existing.id]
            ? notes
            : existing.notes;
        _brightspaceSourceNotes[existing.id] = notes;
        final newlyCompleted = !existing.isCompleted && completedAt != null;
        final deadlineRemoved = existing.dueAt != null && dueAt == null;
        final changed =
            existing.title != title ||
            existing.notes != nextNotes ||
            existing.dueAt != dueAt ||
            newlyCompleted;
        records[existing.id] = PlannerTask(
          id: existing.id,
          title: title,
          notes: nextNotes,
          dueAt: dueAt,
          priority: existing.priority,
          isCompleted: existing.isCompleted || newlyCompleted,
          createdAt: existing.createdAt,
          updatedAt: changed ? syncedAt : existing.updatedAt,
          completedAt: newlyCompleted ? completedAt : existing.completedAt,
          subjectId: existing.subjectId,
          folderId: existing.folderId,
          labelIds: existing.labelIds,
          reminderMinutesBefore: existing.reminderMinutesBefore,
          brightspaceOrigin: existing.brightspaceOrigin,
          brightspaceCourseId: existing.brightspaceCourseId,
          brightspaceItemKind: existing.brightspaceItemKind,
          brightspaceItemId: existing.brightspaceItemId,
          brightspaceSyncedAt: syncedAt,
        );
        if (newlyCompleted) completedTaskIds.add(existing.id);
        if (newlyCompleted || deadlineRemoved) {
          cancelledReminderTaskIds.add(existing.id);
        } else if (!existing.isCompleted &&
            completedAt == null &&
            dueAt != null &&
            changed) {
          activeSyncedTaskIds.add(existing.id);
        }
        if (changed) {
          updated++;
        } else {
          unchanged++;
        }
      }
    }
    _changes.add(records.values.toList());
    return (
      imported: imported,
      updated: updated,
      unchanged: unchanged,
      completedTaskIds: List<int>.unmodifiable(completedTaskIds),
      activeSyncedTaskIds: List<int>.unmodifiable(activeSyncedTaskIds),
      cancelledReminderTaskIds: List<int>.unmodifiable(
        cancelledReminderTaskIds,
      ),
      resolvedImportFolders: importFoldersChanged ? workingImportFolders : null,
    );
  }

  void _checkWrite() {
    if (failWrites) throw StateError('Storage unavailable');
  }

  void _save(
    int id,
    TaskDraft draft,
    bool completed,
    DateTime? completedAt, {
    int? repeatDay,
  }) {
    final now = DateTime.now();
    final previous = records[id];
    records[id] = PlannerTask(
      id: id,
      title: draft.title.trim(),
      notes: draft.notes.trim(),
      dueAt: draft.dueAt,
      doAt: draft.doAt,
      priority: draft.priority,
      isCompleted: completed,
      createdAt: previous?.createdAt ?? now,
      updatedAt: now,
      completedAt: completedAt,
      subjectId: draft.subjectId,
      folderId: draft.folderId,
      labelIds: List.unmodifiable(draft.labelIds),
      reminderMinutesBefore: normalizeTaskReminderForDeadline(
        draft.dueAt,
        draft.reminderMinutesBefore,
      ),
      repeat: draft.repeat,
      repeatDay:
          repeatDay ??
          draft.repeatDayFor(
            previousDueAt: previous?.dueAt,
            previousRepeatDay: previous?.repeatDay,
          ),
      brightspaceOrigin: previous?.brightspaceOrigin,
      brightspaceCourseId: previous?.brightspaceCourseId,
      brightspaceItemKind: previous?.brightspaceItemKind,
      brightspaceItemId: previous?.brightspaceItemId,
      brightspaceSyncedAt: previous?.brightspaceSyncedAt,
    );
    _changes.add(records.values.toList());
  }

  void replaceAll(List<PlannerTask> items) {
    records.clear();
    _brightspaceSourceNotes.clear();
    var maxId = 0;
    for (final task in items) {
      records[task.id] = task;
      if (task.id > maxId) maxId = task.id;
    }
    if (maxId >= _nextId) _nextId = maxId + 1;
    _changes.add(records.values.toList());
  }

  Future<void> close() => _changes.close();
}
