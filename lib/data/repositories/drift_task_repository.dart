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
