import 'package:drift/drift.dart';

import '../../domain/models/brightspace_coursework.dart';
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
  DateTimeColumn get doAt => dateTime().nullable()();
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
  IntColumn get reminderMinutesBefore => integer().nullable()();
  IntColumn get repeat => intEnum<TaskRepeat>().nullable()();
  IntColumn get repeatDay => integer().nullable()();
  TextColumn get brightspaceOrigin => text().nullable()();
  TextColumn get brightspaceCourseId => text().nullable()();
  IntColumn get brightspaceItemKind =>
      intEnum<BrightspaceItemKind>().nullable()();
  TextColumn get brightspaceItemId => text().nullable()();
  DateTimeColumn get brightspaceSyncedAt => dateTime().nullable()();
  TextColumn get brightspaceSourceNotes => text().nullable()();
}

class TaskLabels extends Table {
  IntColumn get taskId =>
      integer().references(Tasks, #id, onDelete: KeyAction.cascade)();
  IntColumn get labelId =>
      integer().references(Labels, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column<Object>> get primaryKey => {taskId, labelId};
}

@DataClassName('ClassScheduleRecord')
class ClassSchedules extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get subjectId =>
      integer().references(Subjects, #id, onDelete: KeyAction.cascade)();
  IntColumn get dayOfWeek => integer()();
  IntColumn get startMinutes => integer()();
  IntColumn get endMinutes => integer()();
  TextColumn get location => text().withDefault(const Constant(''))();
  IntColumn get reminderMinutesBefore => integer().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

@DataClassName('AppMetadataRecord')
class AppMetadata extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(
  tables: [
    Tasks,
    Subjects,
    Folders,
    Labels,
    TaskLabels,
    ClassSchedules,
    AppMetadata,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  static const brightspaceReplaceEpochKey = 'brightspace_replace_epoch';

  @override
  int get schemaVersion => 9;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
      await _createBrightspaceIndex();
    },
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
        if (from < 3) {
          await migrator.addColumn(tasks, tasks.brightspaceOrigin);
          await migrator.addColumn(tasks, tasks.brightspaceCourseId);
          await migrator.addColumn(tasks, tasks.brightspaceItemKind);
          await migrator.addColumn(tasks, tasks.brightspaceItemId);
          await migrator.addColumn(tasks, tasks.brightspaceSyncedAt);
          await _createBrightspaceIndex();
        }
        if (from < 4) {
          await migrator.createTable(classSchedules);
        }
        if (from < 5) {
          await migrator.addColumn(tasks, tasks.reminderMinutesBefore);
          if (from >= 4) {
            await migrator.addColumn(
              classSchedules,
              classSchedules.reminderMinutesBefore,
            );
          }
        }
        if (from < 6) {
          await migrator.addColumn(tasks, tasks.repeat);
          await migrator.addColumn(tasks, tasks.repeatDay);
        }
        if (from < 7) {
          await migrator.addColumn(tasks, tasks.brightspaceSourceNotes);
        }
        if (from < 8) {
          await migrator.addColumn(tasks, tasks.doAt);
        }
        if (from < 9) {
          await migrator.createTable(appMetadata);
        }
      });
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA busy_timeout = 5000');
      await customStatement('PRAGMA journal_mode = WAL');
    },
  );

  Future<int> getBrightspaceReplaceEpoch() async {
    final row =
        await (select(appMetadata)
              ..where((t) => t.key.equals(brightspaceReplaceEpochKey)))
            .getSingleOrNull();
    return int.tryParse(row?.value ?? '') ?? 0;
  }

  Future<int> incrementBrightspaceReplaceEpoch() async {
    final next = await getBrightspaceReplaceEpoch() + 1;
    await into(appMetadata).insertOnConflictUpdate(
      AppMetadataCompanion.insert(
        key: brightspaceReplaceEpochKey,
        value: '$next',
      ),
    );
    return next;
  }

  Future<void> _createBrightspaceIndex() => customStatement(
    'CREATE UNIQUE INDEX IF NOT EXISTS tasks_brightspace_item_unique '
    'ON tasks (brightspace_origin, brightspace_course_id, brightspace_item_kind, brightspace_item_id) '
    'WHERE brightspace_origin IS NOT NULL '
    'AND brightspace_course_id IS NOT NULL '
    'AND brightspace_item_kind IS NOT NULL '
    'AND brightspace_item_id IS NOT NULL',
  );
}
