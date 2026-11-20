import 'package:drift/drift.dart';

import '../../domain/models/planner_task.dart';

part 'app_database.g.dart';

abstract class NamedGroups extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name =>
      text().customConstraint('NOT NULL COLLATE NOCASE UNIQUE')();
}

@DataClassName('SubjectRecord')
class Subjects extends NamedGroups {}

@DataClassName('FolderRecord')
class Folders extends NamedGroups {}

@DataClassName('LabelRecord')
class Labels extends NamedGroups {}

@DataClassName('TaskRecord')
class Tasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1)();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get dueAt => dateTime().nullable()();
  IntColumn get priority => intEnum<TaskPriority>()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  IntColumn get subjectId => integer().nullable().references(
    Subjects,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get folderId => integer().nullable().references(
    Folders,
    #id,
    onDelete: KeyAction.setNull,
  )();
}

class TaskLabels extends Table {
  IntColumn get taskId =>
      integer().references(Tasks, #id, onDelete: KeyAction.cascade)();
  IntColumn get labelId =>
      integer().references(Labels, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column<Object>> get primaryKey => {taskId, labelId};
}

@DriftDatabase(tables: [Tasks, Subjects, Folders, Labels, TaskLabels])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (migrator, from, to) async {
      await transaction(() async {
        if (from < 2) {
          await migrator.createTable(subjects);
          await migrator.createTable(folders);
          await migrator.createTable(labels);
          await migrator.addColumn(tasks, tasks.subjectId);
          await migrator.addColumn(tasks, tasks.folderId);
          await migrator.createTable(taskLabels);
        }
      });
    },
    beforeOpen: (details) => customStatement('PRAGMA foreign_keys = ON'),
  );
}
