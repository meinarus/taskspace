import 'package:drift/drift.dart';

import '../../domain/models/brightspace_account.dart';
import '../../domain/models/brightspace_coursework.dart';
import '../../domain/models/planner_task.dart';
import '../../domain/models/reminder.dart';
import '../database/app_database.dart';
import 'task_repository.dart';

class DriftTaskRepository implements TaskRepository {
  DriftTaskRepository(this._database);

  final AppDatabase _database;

  JoinedSelectStatement<HasResultSet, dynamic> _taskQuery() =>
      _database.select(_database.tasks).join([
        leftOuterJoin(
          _database.taskLabels,
          _database.taskLabels.taskId.equalsExp(_database.tasks.id),
        ),
      ]);

  @override
  Stream<List<PlannerTask>> watchTasks() {
    final query = _taskQuery()
      ..orderBy([
        OrderingTerm.asc(_database.tasks.isCompleted),
        OrderingTerm.desc(_database.tasks.createdAt),
        OrderingTerm.desc(_database.tasks.id),
        OrderingTerm.asc(_database.taskLabels.labelId),
      ]);
    return query.watch().map(_toTasks);
  }

  @override
  Future<List<PlannerTask>> listTasks() async {
    final query = _taskQuery()
      ..orderBy([
        OrderingTerm.asc(_database.tasks.isCompleted),
        OrderingTerm.desc(_database.tasks.createdAt),
        OrderingTerm.desc(_database.tasks.id),
        OrderingTerm.asc(_database.taskLabels.labelId),
      ]);
    return _toTasks(await query.get());
  }

  @override
  Future<PlannerTask?> getTask(int id) async {
    final rows = await (_taskQuery()..where(_database.tasks.id.equals(id)))
        .get();
    final tasks = _toTasks(rows);
    return tasks.isEmpty ? null : tasks.first;
  }

  @override
  Future<int> createTask(TaskDraft draft) {
    final error = TaskDraft.validateTitle(draft.title);
    if (error != null) throw ArgumentError(error);
    final reminderError = validateReminderMinutes(draft.reminderMinutesBefore);
    if (reminderError != null) throw ArgumentError(reminderError);
    if (draft.repeat != null && draft.dueAt == null) {
      throw ArgumentError('A repeating task needs a deadline.');
    }
    final reminderMinutes = normalizeTaskReminderForDeadline(
      draft.dueAt,
      draft.reminderMinutesBefore,
    );
    final now = DateTime.now();
    return _database.transaction(() async {
      final id = await _database
          .into(_database.tasks)
          .insert(
            TasksCompanion.insert(
              title: draft.title.trim(),
              notes: Value(draft.notes.trim()),
              dueAt: Value(draft.dueAt),
              doAt: Value(draft.doAt),
              priority: draft.priority,
              createdAt: now,
              updatedAt: now,
              subjectId: Value(draft.subjectId),
              folderId: Value(draft.folderId),
              reminderMinutesBefore: Value(reminderMinutes),
              repeat: Value(draft.repeat),
              repeatDay: Value(draft.repeatDayFor()),
            ),
          );
      await _writeLabels(id, draft.labelIds);
      return id;
    });
  }

  @override
  Future<void> updateTask(int id, TaskDraft draft) async {
    final error = TaskDraft.validateTitle(draft.title);
    if (error != null) throw ArgumentError(error);
    final reminderError = validateReminderMinutes(draft.reminderMinutesBefore);
    if (reminderError != null) throw ArgumentError(reminderError);
    final reminderMinutes = normalizeTaskReminderForDeadline(
      draft.dueAt,
      draft.reminderMinutesBefore,
    );
    await _database.transaction(() async {
      final previous = await getTask(id);
      if (previous == null) throw StateError('Task no longer exists.');
      if (draft.repeat != null &&
          (draft.dueAt == null ||
              previous.isCompleted ||
              previous.isBrightspaceImported)) {
        throw ArgumentError(
          'Only pending manual tasks with a deadline can repeat.',
        );
      }
      await (_database.update(
        _database.tasks,
      )..where((task) => task.id.equals(id))).write(
        TasksCompanion(
          title: Value(draft.title.trim()),
          notes: Value(draft.notes.trim()),
          dueAt: Value(draft.dueAt),
          doAt: Value(draft.doAt),
          priority: Value(draft.priority),
          updatedAt: Value(DateTime.now()),
          subjectId: Value(draft.subjectId),
          folderId: Value(draft.folderId),
          reminderMinutesBefore: Value(reminderMinutes),
          repeat: Value(draft.repeat),
          repeatDay: Value(
            draft.repeatDayFor(
              previousDueAt: previous.dueAt,
              previousRepeatDay: previous.repeatDay,
            ),
          ),
        ),
      );
      await _writeLabels(id, draft.labelIds);
    });
  }

  @override
  Future<void> deleteTask(int id) async {
    final deleted = await (_database.delete(
      _database.tasks,
    )..where((task) => task.id.equals(id))).go();
    if (deleted == 0) throw StateError('Task no longer exists.');
  }

  @override
  Future<int?> setCompleted(int id, bool completed) => _database.transaction(
    () async {
      final task = await getTask(id);
      if (task == null) throw StateError('Task no longer exists.');
      if (task.isCompleted == completed) return null;

      final now = DateTime.now();
      await (_database.update(
        _database.tasks,
      )..where((row) => row.id.equals(id))).write(
        TasksCompanion(
          isCompleted: Value(completed),
          completedAt: Value(completed ? now : null),
          updatedAt: Value(now),
          repeat: const Value(null),
          repeatDay: const Value(null),
        ),
      );

      final repeat = task.repeat;
      final dueAt = task.dueAt;
      if (!completed || repeat == null || dueAt == null) return null;

      // The next task takes over the repeat rule so reopening this task cannot
      // produce another occurrence.
      final nextDueAt = repeat.nextDeadline(
        dueAt,
        now,
        monthlyDay: task.repeatDay,
      );
      final nextDoAt = task.doAt?.add(nextDueAt.difference(dueAt));
      final nextId = await _database
          .into(_database.tasks)
          .insert(
            TasksCompanion.insert(
              title: task.title,
              notes: Value(task.notes),
              dueAt: Value(nextDueAt),
              doAt: Value(nextDoAt),
              priority: task.priority,
              createdAt: now,
              updatedAt: now,
              subjectId: Value(task.subjectId),
              folderId: Value(task.folderId),
              reminderMinutesBefore: Value(task.reminderMinutesBefore),
              repeat: Value(repeat),
              repeatDay: Value(task.repeatDay),
            ),
          );
      await _writeLabels(nextId, task.labelIds);
      return nextId;
    },
  );

  @override
  Future<int> getBrightspaceReplaceEpoch() =>
      _database.getBrightspaceReplaceEpoch();

  @override
  Future<BrightspaceCourseworkChanges> syncBrightspaceCoursework(
    String origin,
    List<BrightspaceCourseworkItem> items,
    DateTime syncedAt, {
    BrightspaceImportFolders? importFolders,
    int? defaultTaskReminderMinutes,
  }) {
    return _database.transaction(() async {
      final subjectRows = await _database.select(_database.subjects).get();
      final subjectsByName = <String, int>{
        for (final row in subjectRows) row.name.trim().toLowerCase(): row.id,
      };
      final folderRows = await _database.select(_database.folders).get();
      final foldersById = <int, FolderRecord>{
        for (final row in folderRows) row.id: row,
      };
      final foldersByLowerName = <String, FolderRecord>{
        for (final row in folderRows) row.name.trim().toLowerCase(): row,
      };
      var workingImportFolders = importFolders;
      var importFoldersChanged = false;

      final existingRows =
          await (_database.select(_database.tasks)..where(
                (task) =>
                    task.brightspaceOrigin.equals(origin) &
                    task.brightspaceCourseId.isNotNull() &
                    task.brightspaceItemKind.isNotNull() &
                    task.brightspaceItemId.isNotNull(),
              ))
              .get();
      final existingByKey = <(String, BrightspaceItemKind, String), TaskRecord>{
        for (final row in existingRows)
          (
            row.brightspaceCourseId!,
            row.brightspaceItemKind!,
            row.brightspaceItemId!,
          ): row,
      };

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
        switch (destination.target) {
          case BrightspaceFolderTargetKind.inbox:
            return null;
          case BrightspaceFolderTargetKind.folder:
            final id = destination.folderId;
            if (id == null) return null;
            final live = foldersById[id];
            if (live == null) {
              // Folder was deleted by the user — do not recreate it.
              return null;
            }
            if (live.name != destination.folderName) {
              workingImportFolders = routing.withDestination(
                kind,
                BrightspaceFolderDestination.folder(
                  id: live.id,
                  name: live.name,
                ),
              );
              importFoldersChanged = true;
            }
            return live.id;
          case BrightspaceFolderTargetKind.autoDefault:
            final fallbackName = kind == BrightspaceItemKind.quiz
                ? BrightspaceImportFolders.defaultQuizFolderName
                : BrightspaceImportFolders.defaultAssignmentFolderName;
            final rawName = destination.folderName?.trim() ?? '';
            final desiredName = rawName.isEmpty ? fallbackName : rawName;
            final lowerName = desiredName.toLowerCase();
            var match = foldersByLowerName[lowerName];
            if (match == null) {
              final newId = await _database
                  .into(_database.folders)
                  .insert(FoldersCompanion.insert(name: desiredName));
              match = FolderRecord(id: newId, name: desiredName);
              foldersById[newId] = match;
              foldersByLowerName[lowerName] = match;
            }
            workingImportFolders = routing.withDestination(
              kind,
              BrightspaceFolderDestination.folder(
                id: match.id,
                name: match.name,
              ),
            );
            importFoldersChanged = true;
            return match.id;
        }
      }

      for (final item in items) {
        final title = item.title.trim();
        if (title.isEmpty) continue;
        final key = (item.courseId, item.kind, item.itemId);
        if (!seenKeys.add(key)) continue;

        final courseName = item.courseName.trim();
        int? courseSubjectId;
        if (courseName.isNotEmpty) {
          final normalizedCourse = courseName.toLowerCase();
          courseSubjectId =
              subjectsByName[normalizedCourse] ??
              await _database
                  .into(_database.subjects)
                  .insert(SubjectsCompanion.insert(name: courseName));
          subjectsByName[normalizedCourse] = courseSubjectId;
        }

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
            // Default lead time already elapsed before this late import;
            // persist At deadline (0) atomically inside the INSERT transaction.
            initialReminderMinutes = 0;
          }
          final insertedId = await _database
              .into(_database.tasks)
              .insert(
                TasksCompanion.insert(
                  title: title,
                  notes: Value(notes),
                  dueAt: Value(dueAt),
                  priority: TaskPriority.medium,
                  isCompleted: Value(completedAt != null),
                  createdAt: syncedAt,
                  updatedAt: syncedAt,
                  completedAt: Value(completedAt),
                  subjectId: Value(courseSubjectId),
                  folderId: Value(targetFolderId),
                  reminderMinutesBefore: Value(initialReminderMinutes),
                  brightspaceOrigin: Value(origin),
                  brightspaceCourseId: Value(item.courseId),
                  brightspaceItemKind: Value(item.kind),
                  brightspaceItemId: Value(item.itemId),
                  brightspaceSyncedAt: Value(syncedAt),
                  brightspaceSourceNotes: Value(notes),
                ),
              );
          if (completedAt == null && dueAt != null) {
            activeSyncedTaskIds.add(insertedId);
          }
          imported++;
        } else {
          final nextSubjectId = existing.subjectId ?? courseSubjectId;
          final nextNotes = existing.notes == existing.brightspaceSourceNotes
              ? notes
              : existing.notes;
          final newlyCompleted = !existing.isCompleted && completedAt != null;
          final deadlineRemoved = existing.dueAt != null && dueAt == null;
          final changed =
              existing.title != title ||
              existing.notes != nextNotes ||
              existing.dueAt != dueAt ||
              existing.subjectId != nextSubjectId ||
              newlyCompleted;
          await (_database.update(
            _database.tasks,
          )..where((task) => task.id.equals(existing.id))).write(
            TasksCompanion(
              title: Value(title),
              notes: Value(nextNotes),
              dueAt: Value(dueAt),
              subjectId: Value(nextSubjectId),
              isCompleted: newlyCompleted
                  ? const Value(true)
                  : const Value.absent(),
              completedAt: newlyCompleted
                  ? Value(completedAt)
                  : const Value.absent(),
              updatedAt: Value(changed ? syncedAt : existing.updatedAt),
              brightspaceSyncedAt: Value(syncedAt),
              brightspaceSourceNotes: Value(notes),
            ),
          );
          if (newlyCompleted) {
            completedTaskIds.add(existing.id);
          }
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

      return (
        imported: imported,
        updated: updated,
        unchanged: unchanged,
        completedTaskIds: List<int>.unmodifiable(completedTaskIds),
        activeSyncedTaskIds: List<int>.unmodifiable(activeSyncedTaskIds),
        cancelledReminderTaskIds: List<int>.unmodifiable(
          cancelledReminderTaskIds,
        ),
        resolvedImportFolders: importFoldersChanged
            ? workingImportFolders
            : null,
      );
    });
  }

  Future<void> _writeLabels(int taskId, List<int> labelIds) async {
    await (_database.delete(
      _database.taskLabels,
    )..where((link) => link.taskId.equals(taskId))).go();
    await _database.batch(
      (batch) => batch.insertAll(
        _database.taskLabels,
        labelIds
            .toSet()
            .map(
              (id) => TaskLabelsCompanion.insert(taskId: taskId, labelId: id),
            )
            .toList(),
      ),
    );
  }

  List<PlannerTask> _toTasks(List<TypedResult> rows) {
    final records = <int, TaskRecord>{};
    final labels = <int, List<int>>{};
    for (final result in rows) {
      final task = result.readTable(_database.tasks);
      records[task.id] = task;
      final label = result.readTableOrNull(_database.taskLabels);
      if (label != null) (labels[task.id] ??= []).add(label.labelId);
    }
    return List.unmodifiable(
      records.values.map((row) => _toTask(row, labels[row.id] ?? [])),
    );
  }

  PlannerTask _toTask(TaskRecord row, List<int> labels) => PlannerTask(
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
    labelIds: List.unmodifiable(labels),
    reminderMinutesBefore: row.reminderMinutesBefore,
    repeat: row.repeat,
    repeatDay: row.repeatDay,
    brightspaceOrigin: row.brightspaceOrigin,
    brightspaceCourseId: row.brightspaceCourseId,
    brightspaceItemKind: row.brightspaceItemKind,
    brightspaceItemId: row.brightspaceItemId,
    brightspaceSyncedAt: row.brightspaceSyncedAt,
  );
}
