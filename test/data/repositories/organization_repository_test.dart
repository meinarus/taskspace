import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/data/database/app_database.dart';
import 'package:taskspace/data/repositories/drift_organization_repository.dart';
import 'package:taskspace/data/repositories/drift_task_repository.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/domain/models/planner_task.dart';

void main() {
  late AppDatabase database;
  late DriftOrganizationRepository repository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = DriftOrganizationRepository(database);
  });
  tearDown(() => database.close());

  test('Group changes refresh catalog and task streams', () async {
    final subject = await repository.create(OrganizationKind.subject, 'Math');
    final tasks = DriftTaskRepository(database);
    await tasks.createTask(TaskDraft(title: 'Homework', subjectId: subject));
    final catalogChanges = StreamIterator(repository.watchCatalog());
    final taskChanges = StreamIterator(tasks.watchTasks());
    addTearDown(catalogChanges.cancel);
    addTearDown(taskChanges.cancel);
    await catalogChanges.moveNext();
    await taskChanges.moveNext();
    await repository.rename(OrganizationKind.subject, subject, 'Mathematics');
    expect(
      await catalogChanges.moveNext().timeout(const Duration(seconds: 5)),
      isTrue,
    );
    expect(
      catalogChanges.current.nameOf(OrganizationKind.subject, subject),
      'Mathematics',
    );
    await repository.delete(OrganizationKind.subject, subject);
    expect(
      await taskChanges.moveNext().timeout(const Duration(seconds: 5)),
      isTrue,
    );
    expect(taskChanges.current.single.subjectId, isNull);
    expect(taskChanges.current.single.title, 'Homework');
  });

  test(
    'Assigns optional groups and multiple labels without duplicating tasks',
    () async {
      final subject = await repository.create(OrganizationKind.subject, 'Math');
      final folder = await repository.create(
        OrganizationKind.folder,
        'Semester 1',
      );
      final firstLabel = await repository.create(
        OrganizationKind.label,
        'Project',
      );
      final secondLabel = await repository.create(
        OrganizationKind.label,
        'Review',
      );
      final tasks = DriftTaskRepository(database);
      final id = await tasks.createTask(
        TaskDraft(
          title: 'Read chapter 1',
          subjectId: subject,
          folderId: folder,
          labelIds: [firstLabel, secondLabel, firstLabel],
        ),
      );
      final task = (await tasks.getTask(id))!;
      expect(task.subjectId, subject);
      expect(task.folderId, folder);
      expect(task.labelIds, unorderedEquals([firstLabel, secondLabel]));
      expect(await tasks.watchTasks().first, hasLength(1));
      await tasks.setCompleted(id, true);
      await tasks.updateTask(
        id,
        TaskDraft(title: task.title, labelIds: [secondLabel]),
      );
      final changed = (await tasks.getTask(id))!;
      expect(changed.subjectId, isNull);
      expect(changed.folderId, isNull);
      expect(changed.labelIds, [secondLabel]);
      expect(changed.isCompleted, isTrue);
    },
  );

  test(
    'Deleting groups keeps tasks and removes only their assignments',
    () async {
      final subject = await repository.create(OrganizationKind.subject, 'Math');
      final folder = await repository.create(
        OrganizationKind.folder,
        'Projects',
      );
      final label = await repository.create(
        OrganizationKind.label,
        'Group work',
      );
      final tasks = DriftTaskRepository(database);
      final id = await tasks.createTask(
        TaskDraft(
          title: 'Finish report',
          subjectId: subject,
          folderId: folder,
          labelIds: [label],
        ),
      );
      await tasks.setCompleted(id, true);
      await repository.rename(OrganizationKind.subject, subject, 'Mathematics');
      expect((await tasks.getTask(id))!.subjectId, subject);
      await repository.delete(OrganizationKind.subject, subject);
      await repository.delete(OrganizationKind.folder, folder);
      await repository.delete(OrganizationKind.label, label);
      final task = (await tasks.getTask(id))!;
      expect(task.title, 'Finish report');
      expect(task.isCompleted, isTrue);
      expect(task.subjectId, isNull);
      expect(task.folderId, isNull);
      expect(task.labelIds, isEmpty);
      expect(await tasks.watchTasks().first, hasLength(1));
    },
  );

  test('Invalid assignments roll back the entire task save', () async {
    final label = await repository.create(OrganizationKind.label, 'Valid');
    final tasks = DriftTaskRepository(database);
    final id = await tasks.createTask(
      TaskDraft(title: 'Original', labelIds: [label]),
    );
    await expectLater(
      tasks.updateTask(id, const TaskDraft(title: 'Changed', labelIds: [-1])),
      throwsException,
    );
    final task = (await tasks.getTask(id))!;
    expect(task.title, 'Original');
    expect(task.labelIds, [label]);
    await expectLater(
      tasks.createTask(const TaskDraft(title: 'Invalid', subjectId: -1)),
      throwsException,
    );
    expect(await tasks.watchTasks().first, hasLength(1));
    await tasks.deleteTask(id);
    expect(await database.select(database.taskLabels).get(), isEmpty);
  });

  test(
    'Creates, renames, and deletes each kind of group independently',
    () async {
      for (final kind in OrganizationKind.values) {
        final id = await repository.create(kind, '  Coursework  ');
        var catalog = await repository.getCatalog();
        expect(catalog.nameOf(kind, id), 'Coursework');
        await repository.rename(kind, id, 'Semester 1');
        catalog = await repository.getCatalog();
        expect(catalog.nameOf(kind, id), 'Semester 1');
        await repository.delete(kind, id);
        expect((await repository.getCatalog()).ofKind(kind), isEmpty);
      }
    },
  );

  test('Rejects empty names and case-insensitive duplicates', () async {
    for (final kind in OrganizationKind.values) {
      await expectLater(
        repository.create(kind, '  '),
        throwsA(isA<OrganizationException>()),
      );
      final id = await repository.create(kind, 'Math');
      await expectLater(
        repository.create(kind, ' math '),
        throwsA(isA<OrganizationException>()),
      );
      final other = await repository.create(kind, 'Physics');
      await expectLater(
        repository.rename(kind, other, 'MATH'),
        throwsA(isA<OrganizationException>()),
      );
      await repository.rename(kind, id, 'MATH');
      expect((await repository.getCatalog()).ofKind(kind), hasLength(2));
    }
  });

  test('Migrates version 1 without losing tasks or completion data', () async {
    await database.close();
    database = AppDatabase(
      NativeDatabase.memory(
        setup: (sqlite) {
          sqlite.execute('''
        CREATE TABLE tasks (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL, notes TEXT NOT NULL DEFAULT '', due_at INTEGER,
          priority INTEGER NOT NULL, is_completed INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, completed_at INTEGER
        );
        INSERT INTO tasks VALUES (17, 'Original task', 'Keep these notes', 1800000000,
          2, 1, 1700000000, 1700000100, 1700000100);
        PRAGMA user_version = 1;
      ''');
        },
      ),
    );
    repository = DriftOrganizationRepository(database);
    final task = (await DriftTaskRepository(database).getTask(17))!;
    expect(task.title, 'Original task');
    expect(task.notes, 'Keep these notes');
    expect(task.priority.index, 2);
    expect(task.isCompleted, isTrue);
    expect(task.completedAt!.millisecondsSinceEpoch ~/ 1000, 1700000100);
    expect(task.dueAt!.millisecondsSinceEpoch ~/ 1000, 1800000000);
    final row = await database.select(database.tasks).getSingle();
    expect(row.subjectId, isNull);
    expect(row.folderId, isNull);
    expect(await database.select(database.taskLabels).get(), isEmpty);
    final id = await repository.create(OrganizationKind.subject, 'New subject');
    expect(
      (await repository.getCatalog()).nameOf(OrganizationKind.subject, id),
      'New subject',
    );
    expect(
      await database.customSelect('PRAGMA foreign_key_check').get(),
      isEmpty,
    );
  });

  test('ensureItems inserts missing groups idempotently and ignores blanks or case duplicates', () async {
    final existingId = await repository.create(
      OrganizationKind.subject,
      'Algorithms',
    );
    final catalogChanges = StreamIterator(repository.watchCatalog());
    addTearDown(catalogChanges.cancel);
    await catalogChanges.moveNext();

    await repository.ensureItems(OrganizationKind.subject, [
      '  ',
      'algorithms',
      'Operating Systems',
      'operating systems',
      '  Discrete Math  ',
    ]);

    expect(
      await catalogChanges.moveNext().timeout(const Duration(seconds: 5)),
      isTrue,
    );
    final subjects = (await repository.getCatalog()).ofKind(
      OrganizationKind.subject,
    );
    expect(subjects.map((item) => item.name), [
      'Algorithms',
      'Discrete Math',
      'Operating Systems',
    ]);
    expect(
      subjects.firstWhere((item) => item.name == 'Algorithms').id,
      existingId,
    );
  });
}
