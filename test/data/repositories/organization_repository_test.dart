import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/data/database/app_database.dart';
import 'package:taskspace/data/repositories/drift_organization_repository.dart';
import 'package:taskspace/data/repositories/drift_task_repository.dart';
import 'package:taskspace/domain/models/task_organization.dart';

void main() {
  late AppDatabase database;
  late DriftOrganizationRepository repository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = DriftOrganizationRepository(database);
  });
  tearDown(() => database.close());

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
}
