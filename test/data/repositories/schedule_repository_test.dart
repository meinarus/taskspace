import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:taskspace/data/database/app_database.dart';
import 'package:taskspace/data/repositories/drift_organization_repository.dart';
import 'package:taskspace/data/repositories/drift_schedule_repository.dart';
import 'package:taskspace/data/repositories/drift_task_repository.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/task_organization.dart';

void main() {
  test(
    'Creates, orders, updates, and deletes weekly class schedules',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final organization = DriftOrganizationRepository(database);
      final repository = DriftScheduleRepository(database);
      final math = await organization.create(
        OrganizationKind.subject,
        'Discrete Math',
      );
      final se = await organization.create(
        OrganizationKind.subject,
        'Software Engineering',
      );

      final ids = await repository.createSchedules([
        ClassScheduleDraft(
          subjectId: se,
          day: Weekday.wednesday,
          startMinutes: 13 * 60,
          endMinutes: 14 * 60 + 30,
          location: '  Room 302  ',
        ),
        ClassScheduleDraft(
          subjectId: math,
          day: Weekday.monday,
          startMinutes: 9 * 60,
          endMinutes: 10 * 60 + 30,
          location: 'Room 101',
        ),
        ClassScheduleDraft(
          subjectId: se,
          day: Weekday.monday,
          startMinutes: 8 * 60,
          endMinutes: 9 * 60,
        ),
      ]);
      expect(ids, hasLength(3));

      var entries = await repository.watchSchedules().first;
      expect(
        entries.map((e) => (e.day, e.startMinutes, e.subjectName, e.location)),
        [
          (Weekday.monday, 8 * 60, 'Software Engineering', ''),
          (Weekday.monday, 9 * 60, 'Discrete Math', 'Room 101'),
          (Weekday.wednesday, 13 * 60, 'Software Engineering', 'Room 302'),
        ],
      );

      await repository.updateSchedule(
        ids.first,
        ClassScheduleDraft(
          subjectId: math,
          day: Weekday.friday,
          startMinutes: 10 * 60,
          endMinutes: 11 * 60 + 30,
          location: '  Online  ',
        ),
      );
      final updated = (await repository.getSchedule(ids.first))!;
      expect(updated.subjectId, math);
      expect(updated.subjectName, 'Discrete Math');
      expect(updated.day, Weekday.friday);
      expect(updated.startMinutes, 10 * 60);
      expect(updated.endMinutes, 11 * 60 + 30);
      expect(updated.location, 'Online');

      await repository.deleteSchedule(ids.first);
      expect(await repository.getSchedule(ids.first), isNull);
      expect(await repository.watchSchedules().first, hasLength(2));
      await expectLater(repository.deleteSchedule(-1), throwsStateError);
    },
  );

  test('Validates subject, days, and time ranges', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final organization = DriftOrganizationRepository(database);
    final repository = DriftScheduleRepository(database);
    final subject = await organization.create(
      OrganizationKind.subject,
      'Algorithms',
    );

    await expectLater(repository.createSchedules([]), throwsArgumentError);
    await expectLater(
      repository.createSchedules([
        const ClassScheduleDraft(
          subjectId: null,
          day: Weekday.monday,
          startMinutes: 540,
          endMinutes: 600,
        ),
      ]),
      throwsArgumentError,
    );
    await expectLater(
      repository.createSchedules([
        ClassScheduleDraft(
          subjectId: subject,
          day: Weekday.monday,
          startMinutes: 600,
          endMinutes: 600,
        ),
      ]),
      throwsArgumentError,
    );
    await expectLater(
      repository.createSchedules([
        ClassScheduleDraft(
          subjectId: subject,
          day: Weekday.monday,
          startMinutes: 700,
          endMinutes: 600,
        ),
      ]),
      throwsArgumentError,
    );
    expect(await repository.watchSchedules().first, isEmpty);
  });

  test('Reflects subject renames and cascades subject deletion', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final organization = DriftOrganizationRepository(database);
    final repository = DriftScheduleRepository(database);
    final subject = await organization.create(OrganizationKind.subject, 'Math');
    await repository.createSchedules([
      ClassScheduleDraft(
        subjectId: subject,
        day: Weekday.tuesday,
        startMinutes: 9 * 60,
        endMinutes: 10 * 60,
      ),
    ]);

    await organization.rename(OrganizationKind.subject, subject, 'Mathematics');
    expect(
      (await repository.watchSchedules().first).single.subjectName,
      'Mathematics',
    );

    await organization.delete(OrganizationKind.subject, subject);
    expect(await repository.watchSchedules().first, isEmpty);
  });

  test('Persists class schedules across reopen and migrates version 3 without data loss', () async {
    final directory = await Directory.systemTemp.createTemp(
      'taskspace-schedule-test-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'planner.sqlite'));

    var database = AppDatabase(
      NativeDatabase(
        file,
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
              INSERT INTO subjects VALUES (1, 'Software Engineering');
              INSERT INTO tasks VALUES (5, 'Existing v3 task', '', NULL, 1, 0, 1700000000, 1700000000, NULL, 1, NULL, NULL, NULL, NULL, NULL, NULL);
              PRAGMA user_version = 3;
            ''');
        },
      ),
    );

    late int scheduleId;
    try {
      expect(
        (await DriftTaskRepository(database).getTask(5))!.title,
        'Existing v3 task',
      );
      final ids = await DriftScheduleRepository(database).createSchedules([
        const ClassScheduleDraft(
          subjectId: 1,
          day: Weekday.thursday,
          startMinutes: 14 * 60,
          endMinutes: 15 * 60 + 30,
          location: 'Lab 2',
        ),
      ]);
      scheduleId = ids.single;
    } finally {
      await database.close();
    }

    database = AppDatabase(NativeDatabase(file));
    addTearDown(database.close);
    final repo = DriftScheduleRepository(database);
    final restored = (await repo.getSchedule(scheduleId))!;
    expect(restored.subjectName, 'Software Engineering');
    expect(restored.day, Weekday.thursday);
    expect(restored.startMinutes, 14 * 60);
    expect(restored.endMinutes, 15 * 60 + 30);
    expect(restored.location, 'Lab 2');
    expect(restored.reminderMinutesBefore, isNull);

    await repo.updateSchedule(
      scheduleId,
      const ClassScheduleDraft(
        subjectId: 1,
        day: Weekday.thursday,
        startMinutes: 14 * 60,
        endMinutes: 15 * 60 + 30,
        location: 'Lab 2',
        reminderMinutesBefore: 15,
      ),
    );
    expect((await repo.getSchedule(scheduleId))!.reminderMinutesBefore, 15);
    await expectLater(
      repo.createSchedules([
        const ClassScheduleDraft(
          subjectId: 1,
          day: Weekday.friday,
          startMinutes: 9 * 60,
          endMinutes: 10 * 60,
          reminderMinutesBefore: -5,
        ),
      ]),
      throwsArgumentError,
    );
  });
}
