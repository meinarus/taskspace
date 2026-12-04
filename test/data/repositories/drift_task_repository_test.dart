import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:taskspace/data/database/app_database.dart';
import 'package:taskspace/data/repositories/drift_task_repository.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/reminder.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/data/repositories/drift_organization_repository.dart';

void main() {
  test('Completing a repeat creates one independent task and keeps the monthly day', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = DriftTaskRepository(database);
    final organization = DriftOrganizationRepository(database);
    final subject = await organization.create(
      OrganizationKind.subject,
      'History',
    );
    final label = await organization.create(OrganizationKind.label, 'Reading');
    final year = DateTime.now().year + 1;
    final id = await repository.createTask(
      TaskDraft(
        title: 'Monthly reading',
        notes: 'Chapter notes',
        priority: TaskPriority.high,
        subjectId: subject,
        labelIds: [label],
        reminderMinutesBefore: 15,
        dueAt: DateTime(year, 1, 31, 14, 30),
        repeat: TaskRepeat.monthly,
      ),
    );
    final results = await Future.wait([
      repository.setCompleted(id, true),
      repository.setCompleted(id, true),
    ]);
    final nextId = results.nonNulls.single;
    final original = (await repository.getTask(id))!;
    final next = (await repository.getTask(nextId))!;
    expect(original.isCompleted, isTrue);
    expect(original.repeat, isNull);
    expect(next.isCompleted, isFalse);
    expect(next.completedAt, isNull);
    expect(next.dueAt, DateTime(year, 3, 0, 14, 30));
    expect(next.repeatDay, 31);
    expect(next.notes, 'Chapter notes');
    expect(next.priority, TaskPriority.high);
    expect(next.subjectId, subject);
    expect(next.labelIds, [label]);
    expect(next.reminderMinutesBefore, 15);

    await repository.setCompleted(id, false);
    expect(await repository.setCompleted(id, true), isNull);
    expect(await repository.watchTasks().first, hasLength(2));

    await repository.updateTask(
      nextId,
      TaskDraft(
        title: 'Monthly reading',
        dueAt: DateTime(year, 3, 0, 15),
        repeat: TaskRepeat.monthly,
      ),
    );
    final marchId = (await repository.setCompleted(nextId, true))!;
    expect(
      (await repository.getTask(marchId))!.dueAt,
      DateTime(year, 3, 31, 15),
    );
    await repository.updateTask(
      marchId,
      const TaskDraft(title: 'Monthly reading'),
    );
    expect(await repository.setCompleted(marchId, true), isNull);
  });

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

  test('Brightspace sync imports coursework, updates existing records without duplicates, and preserves local state', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = DriftTaskRepository(database);
    final organization = DriftOrganizationRepository(database);
    final folder = await organization.create(OrganizationKind.folder, 'Week 5');
    final label = await organization.create(
      OrganizationKind.label,
      'Important',
    );
    final existingSubject = await organization.create(
      OrganizationKind.subject,
      'software engineering 2',
    );

    final firstSync = DateTime(2026, 11, 21, 10, 0);
    final firstCounts = await repository.syncBrightspaceCoursework(
      'https://school.example',
      [
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Software Engineering 2',
          itemId: '11',
          kind: BrightspaceItemKind.assignment,
          title: 'Lab 1',
          notes: 'Submit PDF',
          dueAt: DateTime(2026, 11, 25, 23, 59),
        ),
        BrightspaceCourseworkItem(
          courseId: '102',
          courseName: 'Algorithms',
          itemId: '21',
          kind: BrightspaceItemKind.quiz,
          title: 'Quiz 1',
          dueAt: DateTime(2026, 11, 26, 12, 0),
        ),
        // Duplicate entry in the same batch should be ignored.
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Software Engineering 2',
          itemId: '11',
          kind: BrightspaceItemKind.assignment,
          title: 'Lab 1',
        ),
      ],
      firstSync,
    );
    expect(
      (firstCounts.imported, firstCounts.updated, firstCounts.unchanged),
      (2, 0, 0),
    );

    var tasks = await repository.watchTasks().first;
    expect(tasks, hasLength(2));
    final lab = tasks.firstWhere((task) => task.brightspaceItemId == '11');
    expect(lab.subjectId, existingSubject);
    expect(lab.isBrightspaceImported, isTrue);
    expect(lab.brightspaceItemKind, BrightspaceItemKind.assignment);

    // Mark completed and add local organization + priority.
    await repository.setCompleted(lab.id, true);
    await repository.updateTask(
      lab.id,
      TaskDraft(
        title: lab.title,
        notes: lab.notes,
        dueAt: lab.dueAt,
        priority: TaskPriority.high,
        subjectId: lab.subjectId,
        folderId: folder,
        labelIds: [label],
      ),
    );

    final secondSync = DateTime(2026, 11, 21, 12, 0);
    final secondCounts = await repository.syncBrightspaceCoursework(
      'https://school.example',
      [
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Software Engineering 2',
          itemId: '11',
          kind: BrightspaceItemKind.assignment,
          title: 'Lab 1 (Revised)',
          notes: 'Submit PDF and ZIP',
          dueAt: DateTime(2026, 11, 27, 23, 59),
        ),
        BrightspaceCourseworkItem(
          courseId: '102',
          courseName: 'Algorithms',
          itemId: '21',
          kind: BrightspaceItemKind.quiz,
          title: 'Quiz 1',
          dueAt: DateTime(2026, 11, 26, 12, 0),
        ),
      ],
      secondSync,
    );
    expect(
      (secondCounts.imported, secondCounts.updated, secondCounts.unchanged),
      (0, 1, 1),
    );
    expect(secondCounts.completedTaskIds, isEmpty);

    tasks = await repository.watchTasks().first;
    expect(tasks, hasLength(2));
    final updatedLab = (await repository.getTask(lab.id))!;
    expect(updatedLab.title, 'Lab 1 (Revised)');
    expect(updatedLab.notes, 'Submit PDF and ZIP');
    expect(updatedLab.dueAt, DateTime(2026, 11, 27, 23, 59));
    expect(updatedLab.isCompleted, isTrue);
    expect(updatedLab.completedAt, isNotNull);
    expect(updatedLab.priority, TaskPriority.high);
    expect(updatedLab.folderId, folder);
    expect(updatedLab.labelIds, [label]);
    expect(updatedLab.brightspaceSyncedAt, secondSync);
  });

  test(
    'Brightspace completion updates the same task and preserves local notes',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final repository = DriftTaskRepository(database);
      const origin = 'https://school.example';
      final submittedAt = DateTime(2026, 11, 21, 10);
      final syncedAt = DateTime(2026, 11, 21, 12);

      BrightspaceCourseworkItem item(
        String id, {
        DateTime? completedAt,
        String notes = 'Instructions',
      }) => BrightspaceCourseworkItem(
        courseId: '101',
        courseName: 'Software Engineering',
        itemId: id,
        kind: BrightspaceItemKind.assignment,
        title: 'Lab $id',
        notes: notes,
        completedAt: completedAt,
      );

      await repository.syncBrightspaceCoursework(origin, [item('1')], syncedAt);
      final original = (await repository.watchTasks().first).single;
      await repository.updateTask(
        original.id,
        TaskDraft(
          title: original.title,
          notes: 'My own notes',
          priority: TaskPriority.high,
          subjectId: original.subjectId,
        ),
      );

      final confirmed = item(
        '1',
        completedAt: submittedAt,
        notes: 'Revised instructions',
      );
      final alreadyDone = item('2', completedAt: submittedAt);
      final counts = await repository.syncBrightspaceCoursework(origin, [
        confirmed,
        alreadyDone,
      ], syncedAt);
      expect(counts.imported, 1);
      expect(counts.updated, 1);
      expect(counts.completedTaskIds, [original.id]);
      final updated = (await repository.getTask(original.id))!;
      expect(updated.isCompleted, isTrue);
      expect(updated.completedAt, submittedAt);
      expect(updated.notes, 'My own notes');
      expect(updated.priority, TaskPriority.high);
      final imported = (await repository.watchTasks().first).singleWhere(
        (task) => task.id != original.id,
      );
      expect(imported.isCompleted, isTrue);
      expect(imported.completedAt, submittedAt);

      final repeated = await repository.syncBrightspaceCoursework(origin, [
        confirmed,
        item('2'),
      ], syncedAt.add(const Duration(hours: 1)));
      expect(repeated.unchanged, 2);
      expect(repeated.completedTaskIds, isEmpty);
      expect((await repository.getTask(imported.id))!.completedAt, submittedAt);
    },
  );

  test(
    'Migrates version 2 without losing tasks or organization data',
    () async {
      final database = AppDatabase(
        NativeDatabase.memory(
          setup: (sqlite) {
            sqlite.execute('''
              CREATE TABLE subjects (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL COLLATE NOCASE UNIQUE);
              CREATE TABLE folders (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL COLLATE NOCASE UNIQUE);
              CREATE TABLE labels (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL COLLATE NOCASE UNIQUE);
              CREATE TABLE tasks (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                title TEXT NOT NULL,
                notes TEXT NOT NULL DEFAULT '',
                due_at INTEGER,
                priority INTEGER NOT NULL,
                is_completed INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                completed_at INTEGER,
                subject_id INTEGER REFERENCES subjects(id) ON DELETE SET NULL,
                folder_id INTEGER REFERENCES folders(id) ON DELETE SET NULL
              );
              CREATE TABLE task_labels (
                task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
                label_id INTEGER NOT NULL REFERENCES labels(id) ON DELETE CASCADE,
                PRIMARY KEY (task_id, label_id)
              );
              INSERT INTO subjects VALUES (1, 'Math');
              INSERT INTO tasks VALUES (9, 'Existing v2 task', 'Notes', 1800000000, 1, 0, 1700000000, 1700000000, NULL, 1, NULL);
              PRAGMA user_version = 2;
            ''');
          },
        ),
      );
      addTearDown(database.close);

      final repository = DriftTaskRepository(database);
      final existing = (await repository.getTask(9))!;
      expect(existing.title, 'Existing v2 task');
      expect(existing.subjectId, 1);
      expect(existing.isBrightspaceImported, isFalse);

      final counts = await repository.syncBrightspaceCoursework(
        'https://school.example',
        const [
          BrightspaceCourseworkItem(
            courseId: '101',
            courseName: 'Math',
            itemId: '55',
            kind: BrightspaceItemKind.assignment,
            title: 'Imported Assignment',
          ),
        ],
        DateTime(2026, 11, 21),
      );
      expect((counts.imported, counts.updated, counts.unchanged), (1, 0, 0));
      expect(await repository.watchTasks().first, hasLength(2));
    },
  );

  test('Persists task reminders, clears reminder when deadline removed, and migrates version 4', () async {
    final database = AppDatabase(
      NativeDatabase.memory(
        setup: (sqlite) {
          sqlite.execute('''
              CREATE TABLE subjects (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL COLLATE NOCASE UNIQUE);
              CREATE TABLE folders (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL COLLATE NOCASE UNIQUE);
              CREATE TABLE labels (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL COLLATE NOCASE UNIQUE);
              CREATE TABLE tasks (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                title TEXT NOT NULL,
                notes TEXT NOT NULL DEFAULT '',
                due_at INTEGER,
                priority INTEGER NOT NULL,
                is_completed INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                completed_at INTEGER,
                subject_id INTEGER REFERENCES subjects(id) ON DELETE SET NULL,
                folder_id INTEGER REFERENCES folders(id) ON DELETE SET NULL,
                brightspace_origin TEXT,
                brightspace_course_id TEXT,
                brightspace_item_kind INTEGER,
                brightspace_item_id TEXT,
                brightspace_synced_at INTEGER
              );
              CREATE TABLE task_labels (
                task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
                label_id INTEGER NOT NULL REFERENCES labels(id) ON DELETE CASCADE,
                PRIMARY KEY (task_id, label_id)
              );
              CREATE TABLE class_schedules (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                subject_id INTEGER NOT NULL REFERENCES subjects(id) ON DELETE CASCADE,
                day_of_week INTEGER NOT NULL,
                start_minutes INTEGER NOT NULL,
                end_minutes INTEGER NOT NULL,
                location TEXT NOT NULL DEFAULT '',
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
              );
              INSERT INTO tasks VALUES (3, 'Existing v4 task', '', NULL, 1, 0, 1700000000, 1700000000, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
              PRAGMA user_version = 4;
            ''');
        },
      ),
    );
    addTearDown(database.close);
    final repository = DriftTaskRepository(database);
    expect((await repository.getTask(3))!.reminderMinutesBefore, isNull);

    final dueAt = DateTime(2026, 12, 5, 17, 0);
    final id = await repository.createTask(
      TaskDraft(
        title: 'Task with reminder',
        dueAt: dueAt,
        reminderMinutesBefore: 60,
      ),
    );
    expect((await repository.getTask(id))!.reminderMinutesBefore, 60);

    // Removing deadline clears reminderMinutesBefore.
    await repository.updateTask(
      id,
      const TaskDraft(
        title: 'Task without deadline',
        dueAt: null,
        reminderMinutesBefore: 60,
      ),
    );
    expect((await repository.getTask(id))!.reminderMinutesBefore, isNull);

    expect(
      () => repository.createTask(
        TaskDraft(
          title: 'Invalid reminder',
          dueAt: dueAt,
          reminderMinutesBefore: -5,
        ),
      ),
      throwsArgumentError,
    );
  });

  test('syncBrightspaceCoursework routes new imports transactionally, preserves manual moves, handles deletion and renames, and skips blank titles', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = DriftTaskRepository(database);
    final organization = DriftOrganizationRepository(database);
    const origin = 'https://school.example';
    final syncedAt = DateTime(2026, 12, 1, 9, 0);

    // 1. Blank-title items must NOT trigger lazy folder creation.
    final blankCounts = await repository.syncBrightspaceCoursework(
      origin,
      const [
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Math',
          itemId: 'blank-1',
          kind: BrightspaceItemKind.assignment,
          title: '   ',
        ),
      ],
      syncedAt,
      importFolders: const BrightspaceImportFolders(),
    );
    expect(blankCounts.imported, 0);
    expect(blankCounts.resolvedImportFolders, isNull);
    expect(
      (await organization.getCatalog()).ofKind(OrganizationKind.folder),
      isEmpty,
    );

    // 2. Existing case-insensitive folder is matched instead of duplicated,
    // and only imported kinds are lazily created.
    final existingAssignmentsId = await organization.create(
      OrganizationKind.folder,
      'assignments',
    );
    final firstCounts = await repository.syncBrightspaceCoursework(
      origin,
      const [
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Math',
          itemId: 'a1',
          kind: BrightspaceItemKind.assignment,
          title: 'Problem Set 1',
        ),
      ],
      syncedAt,
      importFolders: const BrightspaceImportFolders(),
    );
    expect(firstCounts.imported, 1);
    final allFoldersAfterFirst = (await organization.getCatalog()).ofKind(
      OrganizationKind.folder,
    );
    expect(allFoldersAfterFirst.map((f) => f.name), ['assignments']);
    expect(
      firstCounts.resolvedImportFolders!.assignments,
      BrightspaceFolderDestination.folder(
        id: existingAssignmentsId,
        name: 'assignments',
      ),
    );
    // Quizzes folder was not created because no quiz arrived.
    expect(
      firstCounts.resolvedImportFolders!.quizzes,
      const BrightspaceFolderDestination.autoDefault('Quizzes'),
    );

    final firstTask = (await repository.watchTasks().first).single;
    expect(firstTask.folderId, existingAssignmentsId);

    // 3. Moving an existing task back to Inbox (folderId: null) is preserved on re-sync.
    await repository.updateTask(
      firstTask.id,
      TaskDraft(
        title: firstTask.title,
        notes: firstTask.notes,
        dueAt: firstTask.dueAt,
        priority: firstTask.priority,
        subjectId: firstTask.subjectId,
        folderId: null,
      ),
    );
    await repository.syncBrightspaceCoursework(
      origin,
      const [
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Math',
          itemId: 'a1',
          kind: BrightspaceItemKind.assignment,
          title: 'Problem Set 1 (Updated)',
        ),
      ],
      syncedAt.add(const Duration(hours: 1)),
      importFolders: firstCounts.resolvedImportFolders,
    );
    final updatedFirst = (await repository.getTask(firstTask.id))!;
    expect(updatedFirst.title, 'Problem Set 1 (Updated)');
    expect(updatedFirst.folderId, isNull);

    // 4. Renaming the folder in Organization stays linked by ID and syncs live name back.
    await organization.rename(
      OrganizationKind.folder,
      existingAssignmentsId,
      'Homework',
    );
    final afterRename = await repository.syncBrightspaceCoursework(
      origin,
      const [
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Math',
          itemId: 'a2',
          kind: BrightspaceItemKind.assignment,
          title: 'Problem Set 2',
        ),
      ],
      syncedAt.add(const Duration(hours: 2)),
      importFolders: firstCounts.resolvedImportFolders,
    );
    final secondTask = (await repository.watchTasks().first).singleWhere(
      (t) => t.title == 'Problem Set 2',
    );
    expect(secondTask.folderId, existingAssignmentsId);
    expect(
      afterRename.resolvedImportFolders!.assignments,
      BrightspaceFolderDestination.folder(
        id: existingAssignmentsId,
        name: 'Homework',
      ),
    );

    // 5. Per-kind Inbox routes quizzes to Inbox without creating Quizzes folder.
    final perKindInboxFolders = afterRename.resolvedImportFolders!.copyWith(
      quizzes: const BrightspaceFolderDestination.inbox(),
    );
    await repository.syncBrightspaceCoursework(
      origin,
      const [
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Math',
          itemId: 'q1',
          kind: BrightspaceItemKind.quiz,
          title: 'Quiz 1',
        ),
      ],
      syncedAt.add(const Duration(hours: 3)),
      importFolders: perKindInboxFolders,
    );
    final quizTask = (await repository.watchTasks().first).singleWhere(
      (t) => t.title == 'Quiz 1',
    );
    expect(quizTask.folderId, isNull);
    expect(
      (await organization.getCatalog())
          .ofKind(OrganizationKind.folder)
          .map((f) => f.name),
      ['Homework'],
    );

    // 6. Deleting a bound folder routes new imports to Inbox without recreating it.
    await organization.delete(OrganizationKind.folder, existingAssignmentsId);
    await repository.syncBrightspaceCoursework(
      origin,
      const [
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Math',
          itemId: 'a3',
          kind: BrightspaceItemKind.assignment,
          title: 'Problem Set 3',
        ),
      ],
      syncedAt.add(const Duration(hours: 4)),
      importFolders: perKindInboxFolders,
    );
    final thirdTask = (await repository.watchTasks().first).singleWhere(
      (t) => t.title == 'Problem Set 3',
    );
    expect(thirdTask.folderId, isNull);
    expect(
      (await organization.getCatalog()).ofKind(OrganizationKind.folder),
      isEmpty,
    );
  });

  test('Brightspace sync reports activeSyncedTaskIds and cancelledReminderTaskIds, persists late-import At deadline atomically, and preserves muted sentinel across deadline removal', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = DriftTaskRepository(database);
    const origin = 'https://school.example';
    final syncedAt = DateTime(2026, 12, 1, 10, 0);

    // 1. First sync:
    // - a1: normal future deadline (3 days ahead) -> inherits default (null)
    // - a2: late import (6 hours ahead, inside 1440m default window) -> atomic 0 (At deadline)
    // - a3: already completed on Brightspace -> excluded from activeSyncedTaskIds
    // - a4: late import when defaultTaskReminderMinutes is null -> stays null (never forced to 0)
    final first = await repository.syncBrightspaceCoursework(
      origin,
      [
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Math',
          itemId: 'a1',
          kind: BrightspaceItemKind.assignment,
          title: 'Future Homework',
          dueAt: syncedAt.add(const Duration(days: 3)),
        ),
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Math',
          itemId: 'a2',
          kind: BrightspaceItemKind.assignment,
          title: 'Urgent Quiz',
          dueAt: syncedAt.add(const Duration(hours: 6)),
        ),
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Math',
          itemId: 'a3',
          kind: BrightspaceItemKind.assignment,
          title: 'Already Done',
          dueAt: syncedAt.add(const Duration(days: 2)),
          completedAt: syncedAt.subtract(const Duration(hours: 1)),
        ),
      ],
      syncedAt,
      defaultTaskReminderMinutes: 1440,
    );

    final allAfterFirst = await repository.listTasks();
    final futureTask = allAfterFirst.singleWhere(
      (t) => t.brightspaceItemId == 'a1',
    );
    final lateTask = allAfterFirst.singleWhere(
      (t) => t.brightspaceItemId == 'a2',
    );
    final doneTask = allAfterFirst.singleWhere(
      (t) => t.brightspaceItemId == 'a3',
    );

    expect(futureTask.reminderMinutesBefore, isNull);
    expect(lateTask.reminderMinutesBefore, 0);
    expect(doneTask.isCompleted, isTrue);
    expect(
      first.activeSyncedTaskIds,
      unorderedEquals([futureTask.id, lateTask.id]),
    );
    expect(first.activeSyncedTaskIds, isNot(contains(doneTask.id)));
    expect(first.completedTaskIds, isEmpty);
    expect(first.cancelledReminderTaskIds, isEmpty);

    // Manual-only default (null) never forces late imports to 0.
    await repository.syncBrightspaceCoursework(
      origin,
      [
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Math',
          itemId: 'a4',
          kind: BrightspaceItemKind.assignment,
          title: 'Manual Only Late Item',
          dueAt: syncedAt.add(const Duration(hours: 4)),
        ),
      ],
      syncedAt,
      defaultTaskReminderMinutes: null,
    );
    final manualLate = (await repository.listTasks()).singleWhere(
      (t) => t.brightspaceItemId == 'a4',
    );
    expect(manualLate.reminderMinutesBefore, isNull);

    // 2. Second sync:
    // - a1 loses its deadline (dueAt becomes null) -> in cancelledReminderTaskIds
    // - a2 becomes completed on Brightspace -> in both completedTaskIds and cancelledReminderTaskIds, NOT activeSyncedTaskIds
    final second = await repository.syncBrightspaceCoursework(
      origin,
      [
        const BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Math',
          itemId: 'a1',
          kind: BrightspaceItemKind.assignment,
          title: 'Future Homework',
          dueAt: null,
        ),
        BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Math',
          itemId: 'a2',
          kind: BrightspaceItemKind.assignment,
          title: 'Urgent Quiz',
          dueAt: syncedAt.add(const Duration(hours: 6)),
          completedAt: syncedAt.add(const Duration(minutes: 30)),
        ),
      ],
      syncedAt.add(const Duration(hours: 1)),
      defaultTaskReminderMinutes: 1440,
    );
    expect(second.completedTaskIds, [lateTask.id]);
    expect(
      second.cancelledReminderTaskIds,
      unorderedEquals([futureTask.id, lateTask.id]),
    );
    expect(second.activeSyncedTaskIds, isEmpty);

    // 3. Muted sentinel (-1) is preserved when dueAt is removed, while custom >= 0 clears to null.
    final mutedId = await repository.createTask(
      TaskDraft(
        title: 'Muted Task',
        dueAt: syncedAt.add(const Duration(days: 2)),
        reminderMinutesBefore: reminderMutedSentinel,
      ),
    );
    await repository.updateTask(
      mutedId,
      const TaskDraft(
        title: 'Muted Task',
        dueAt: null,
        reminderMinutesBefore: reminderMutedSentinel,
      ),
    );
    expect(
      (await repository.getTask(mutedId))!.reminderMinutesBefore,
      reminderMutedSentinel,
    );

    final customId = await repository.createTask(
      TaskDraft(
        title: 'Custom Task',
        dueAt: syncedAt.add(const Duration(days: 2)),
        reminderMinutesBefore: 30,
      ),
    );
    await repository.updateTask(
      customId,
      const TaskDraft(
        title: 'Custom Task',
        dueAt: null,
        reminderMinutesBefore: 30,
      ),
    );
    expect((await repository.getTask(customId))!.reminderMinutesBefore, isNull);
  });
}
