import 'dart:async';

import 'package:taskspace/data/repositories/task_repository.dart';
import 'package:taskspace/domain/models/planner_task.dart';

class MemoryTaskRepository implements TaskRepository {
  final records = <int, PlannerTask>{};
  final _changes = StreamController<List<PlannerTask>>.broadcast();
  int _nextId = 1;
  bool failWrites = false;

  @override
  Stream<List<PlannerTask>> watchTasks() => Stream.multi((controller) {
    controller.add(records.values.toList());
    final subscription = _changes.stream.listen(controller.add);
    controller.onCancel = subscription.cancel;
  });

  @override
  Future<PlannerTask?> getTask(int id) async => records[id];

  @override
  Future<int> createTask(TaskDraft draft) async {
    _checkWrite();
    final id = _nextId++;
    _save(id, draft, false, null);
    return id;
  }

  @override
  Future<void> updateTask(int id, TaskDraft draft) async {
    _checkWrite();
    final previous = records[id]!;
    _save(id, draft, previous.isCompleted, previous.completedAt);
  }

  @override
  Future<void> deleteTask(int id) async {
    _checkWrite();
    records.remove(id);
    _changes.add(records.values.toList());
  }

  @override
  Future<void> setCompleted(int id, bool completed) async {
    _checkWrite();
    final previous = records[id]!;
    _save(
      id,
      TaskDraft(
        title: previous.title,
        notes: previous.notes,
        dueAt: previous.dueAt,
        priority: previous.priority,
        subjectId: previous.subjectId,
        folderId: previous.folderId,
        labelIds: previous.labelIds,
      ),
      completed,
      completed ? DateTime.now() : null,
    );
  }

  void _checkWrite() {
    if (failWrites) throw StateError('Storage unavailable');
  }

  void _save(int id, TaskDraft draft, bool completed, DateTime? completedAt) {
    final now = DateTime.now();
    records[id] = PlannerTask(
      id: id,
      title: draft.title.trim(),
      notes: draft.notes.trim(),
      dueAt: draft.dueAt,
      priority: draft.priority,
      isCompleted: completed,
      createdAt: records[id]?.createdAt ?? now,
      updatedAt: now,
      completedAt: completedAt,
      subjectId: draft.subjectId,
      folderId: draft.folderId,
      labelIds: List.unmodifiable(draft.labelIds),
    );
    _changes.add(records.values.toList());
  }

  Future<void> close() => _changes.close();
}
