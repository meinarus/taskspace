import 'package:drift/drift.dart';

import '../../domain/models/planner_task.dart';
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
    final now = DateTime.now();
    return _database.transaction(() async {
      final id = await _database
          .into(_database.tasks)
          .insert(
            TasksCompanion.insert(
              title: draft.title.trim(),
              notes: Value(draft.notes.trim()),
              dueAt: Value(draft.dueAt),
              priority: draft.priority,
              createdAt: now,
              updatedAt: now,
              subjectId: Value(draft.subjectId),
              folderId: Value(draft.folderId),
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
    await _database.transaction(() async {
      final changed =
          await (_database.update(
            _database.tasks,
          )..where((task) => task.id.equals(id))).write(
            TasksCompanion(
              title: Value(draft.title.trim()),
              notes: Value(draft.notes.trim()),
              dueAt: Value(draft.dueAt),
              priority: Value(draft.priority),
              updatedAt: Value(DateTime.now()),
              subjectId: Value(draft.subjectId),
              folderId: Value(draft.folderId),
            ),
          );
      if (changed == 0) throw StateError('Task no longer exists.');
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
  Future<void> setCompleted(int id, bool completed) async {
    final now = DateTime.now();
    final changed =
        await (_database.update(_database.tasks)..where(
              (task) =>
                  task.id.equals(id) & task.isCompleted.equals(!completed),
            ))
            .write(
              TasksCompanion(
                isCompleted: Value(completed),
                completedAt: Value(completed ? now : null),
                updatedAt: Value(now),
              ),
            );
    if (changed == 0 && await getTask(id) == null) {
      throw StateError('Task no longer exists.');
    }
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
    priority: row.priority,
    isCompleted: row.isCompleted,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    completedAt: row.completedAt,
    subjectId: row.subjectId,
    folderId: row.folderId,
    labelIds: List.unmodifiable(labels),
  );
}
