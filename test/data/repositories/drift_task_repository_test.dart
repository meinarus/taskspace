import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:taskspace/data/database/app_database.dart';
import 'package:taskspace/data/repositories/drift_task_repository.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/data/repositories/drift_organization_repository.dart';

void main() {
  test('Completion can be reversed and editing preserves its status', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = DriftTaskRepository(database);
    final id = await repository.createTask(
      const TaskDraft(title: 'Finish report'),
    );
    await repository.setCompleted(id, true);
    final completed = (await repository.getTask(id))!;
    expect(completed.isCompleted, isTrue);
    expect(completed.completedAt, isNotNull);
    await repository.setCompleted(id, true);
    expect((await repository.getTask(id))!.completedAt, completed.completedAt);

    await repository.updateTask(
      id,
      const TaskDraft(title: 'Finish revised report'),
    );
    final edited = (await repository.getTask(id))!;
    expect(edited.isCompleted, isTrue);
    expect(edited.completedAt, completed.completedAt);

    await repository.setCompleted(id, false);
    final reopened = (await repository.getTask(id))!;
    expect(reopened.isCompleted, isFalse);
    expect(reopened.completedAt, isNull);
    expect(reopened.title, 'Finish revised report');
    await expectLater(repository.setCompleted(-1, true), throwsStateError);
  });

  test(
    'Edits task fields and clears a removed deadline without duplicating it',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final repository = DriftTaskRepository(database);
      final id = await repository.createTask(
        TaskDraft(
          title: 'Draft proposal',
          dueAt: DateTime(2026, 11, 20),
          priority: TaskPriority.high,
        ),
      );
      final created = (await repository.getTask(id))!;
      await repository.updateTask(
        id,
        const TaskDraft(
          title: 'Revise proposal',
          notes: 'Check requirements.',
          priority: TaskPriority.low,
        ),
      );

      final updated = (await repository.getTask(id))!;
      expect(updated.title, 'Revise proposal');
      expect(updated.notes, 'Check requirements.');
      expect(updated.priority, TaskPriority.low);
      expect(updated.dueAt, isNull);
      expect(updated.createdAt, created.createdAt);
      expect(await repository.watchTasks().first, hasLength(1));
      await expectLater(
        repository.updateTask(id, const TaskDraft(title: '  ')),
        throwsArgumentError,
      );
      expect((await repository.getTask(id))!.title, 'Revise proposal');
    },
  );

  test('Deleting a task removes it and editing a missing task does not recreate it', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = DriftTaskRepository(database);
    final id = await repository.createTask(
      const TaskDraft(title: 'Temporary task'),
    );
    await repository.deleteTask(id);
    expect(await repository.getTask(id), isNull);
    expect(await repository.watchTasks().first, isEmpty);
    await expectLater(
      repository.updateTask(id, const TaskDraft(title: 'Changed')),
      throwsStateError,
    );
    expect(await repository.watchTasks().first, isEmpty);
  });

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
    late int subject;
    late int folder;
    late int label;
    try {
      final organization = DriftOrganizationRepository(database);
      subject = await organization.create(
        OrganizationKind.subject,
        'Software Engineering',
      );
      folder = await organization.create(OrganizationKind.folder, 'Proposals');
      label = await organization.create(OrganizationKind.label, 'Group work');
      id = await DriftTaskRepository(database).createTask(
        TaskDraft(
          title: 'Submit proposal',
          notes: 'Include the diagrams.',
          dueAt: dueAt,
          priority: TaskPriority.high,
          subjectId: subject,
          folderId: folder,
          labelIds: [label],
        ),
      );
      await DriftTaskRepository(database).setCompleted(id, true);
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
    expect(restored.isCompleted, isTrue);
    expect(restored.completedAt, isNotNull);
    expect(restored.subjectId, subject);
    expect(restored.folderId, folder);
    expect(restored.labelIds, [label]);
    final catalog = await DriftOrganizationRepository(database).getCatalog();
    expect(
      catalog.nameOf(OrganizationKind.subject, subject),
      'Software Engineering',
    );
    expect(catalog.nameOf(OrganizationKind.folder, folder), 'Proposals');
    expect(catalog.nameOf(OrganizationKind.label, label), 'Group work');
  });
}
