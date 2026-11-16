import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:taskspace/data/database/app_database.dart';
import 'package:taskspace/data/repositories/drift_task_repository.dart';
import 'package:taskspace/domain/models/planner_task.dart';

void main() {
  test('Creates tasks with trimmed text and optional deadlines', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = DriftTaskRepository(database);
    final id = await repository.createTask(
      const TaskDraft(title: '  Read chapter 2  ', notes: '  Pages 10–20  '),
    );

    final task = (await repository.getTask(id))!;
    expect(task.title, 'Read chapter 2');
    expect(task.notes, 'Pages 10–20');
    expect(task.dueAt, isNull);
    expect(task.priority, TaskPriority.medium);
    expect(task.isCompleted, isFalse);
    expect(task.completedAt, isNull);
  });

  test('Rejects blank titles without creating a record', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = DriftTaskRepository(database);

    expect(
      () => repository.createTask(const TaskDraft(title: '   ')),
      throwsArgumentError,
    );
    expect(await repository.watchTasks().first, isEmpty);
  });

  test('Task details survive closing and reopening the database', () async {
    final directory = await Directory.systemTemp.createTemp('taskspace-test-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'planner.sqlite'));
    var database = AppDatabase(NativeDatabase(file));
    final dueAt = DateTime(2026, 11, 20, 14, 30);
    late int id;
    try {
      id = await DriftTaskRepository(database).createTask(
        TaskDraft(
          title: 'Submit proposal',
          notes: 'Include the diagrams.',
          dueAt: dueAt,
          priority: TaskPriority.high,
        ),
      );
    } finally {
      await database.close();
    }

    database = AppDatabase(NativeDatabase(file));
    addTearDown(database.close);
    final restored = (await DriftTaskRepository(database).getTask(id))!;
    expect(restored.title, 'Submit proposal');
    expect(restored.notes, 'Include the diagrams.');
    expect(restored.dueAt, dueAt);
    expect(restored.priority, TaskPriority.high);
  });
}
