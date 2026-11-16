import 'package:drift/drift.dart';

import '../../domain/models/planner_task.dart';
import '../database/app_database.dart';
import 'task_repository.dart';

class DriftTaskRepository implements TaskRepository {
  DriftTaskRepository(this._database);

  final AppDatabase _database;

  @override
  Stream<List<PlannerTask>> watchTasks() {
    final query = _database.select(_database.tasks)
      ..orderBy([
        (task) => OrderingTerm.asc(task.isCompleted),
        (task) => OrderingTerm.desc(task.createdAt),
        (task) => OrderingTerm.desc(task.id),
      ]);
    return query.watch().map((rows) => rows.map(_toTask).toList());
  }

  @override
  Future<PlannerTask?> getTask(int id) async {
    final row = await (_database.select(
      _database.tasks,
    )..where((task) => task.id.equals(id))).getSingleOrNull();
    return row == null ? null : _toTask(row);
  }

  @override
  Future<int> createTask(TaskDraft draft) {
    final error = TaskDraft.validateTitle(draft.title);
    if (error != null) throw ArgumentError(error);
    final now = DateTime.now();
    return _database
        .into(_database.tasks)
        .insert(
          TasksCompanion.insert(
            title: draft.title.trim(),
            notes: Value(draft.notes.trim()),
            dueAt: Value(draft.dueAt),
            priority: draft.priority,
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  @override
  Future<void> updateTask(int id, TaskDraft draft) async {
    final error = TaskDraft.validateTitle(draft.title);
    if (error != null) throw ArgumentError(error);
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
          ),
        );
    if (changed == 0) throw StateError('Task no longer exists.');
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

  PlannerTask _toTask(TaskRecord row) => PlannerTask(
    id: row.id,
    title: row.title,
    notes: row.notes,
    dueAt: row.dueAt,
    priority: row.priority,
    isCompleted: row.isCompleted,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    completedAt: row.completedAt,
  );
}
