import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/data/database/app_database.dart';
import 'package:taskspace/data/repositories/backup_repository.dart';
import 'package:taskspace/data/repositories/drift_organization_repository.dart';
import 'package:taskspace/data/repositories/drift_schedule_repository.dart';
import 'package:taskspace/data/repositories/drift_task_repository.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_backup.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/task_organization.dart';

void main() {
  group('PlannerBackup.parseJson validation', () {
    Map<String, dynamic> validJson() => {
      'format': PlannerBackup.formatId,
      'version': PlannerBackup.currentVersion,
      'exportedAt': '2026-11-23T12:00:00.000Z',
      'subjects': [
        {'id': 1, 'name': 'Math'},
      ],
      'folders': [
        {'id': 2, 'name': 'School'},
      ],
      'labels': [
        {'id': 3, 'name': 'Exam'},
      ],
      'tasks': [
        {
          'id': 10,
          'title': 'Finish Calculus Homework',
          'notes': 'Problems 1-10',
          'dueAt': '2026-11-25T23:59:00.000Z',
          'priority': 'high',
          'isCompleted': false,
          'createdAt': '2026-11-20T09:00:00.000Z',
          'updatedAt': '2026-11-20T09:00:00.000Z',
          'completedAt': null,
          'subjectId': 1,
          'folderId': 2,
          'labelIds': [3],
          'reminderMinutesBefore': 60,
        },
      ],
      'schedules': [
        {
          'id': 5,
          'subjectId': 1,
          'dayOfWeek': 1,
          'startMinutes': 540,
          'endMinutes': 630,
          'location': 'Room 101',
          'reminderMinutesBefore': 15,
          'createdAt': '2026-11-20T09:00:00.000Z',
          'updatedAt': '2026-11-20T09:00:00.000Z',
        },
      ],
    };

    test('parses a version 1 backup without a repeat rule', () {
      final oldBackup = validJson()..['version'] = 1;
      expect(
        PlannerBackup.parseJson(jsonEncode(oldBackup)).tasks.single.repeat,
        isNull,
      );
    });

    test('parses a valid backup JSON document', () {
      final parsed = PlannerBackup.parseJson(jsonEncode(validJson()));
      expect(parsed.subjects.single.name, 'Math');
      expect(parsed.folders.single.name, 'School');
      expect(parsed.labels.single.name, 'Exam');
      expect(parsed.tasks.single.title, 'Finish Calculus Homework');
      expect(parsed.tasks.single.labelIds, [3]);
      expect(parsed.tasks.single.reminderMinutesBefore, 60);
      expect(parsed.schedules.single.reminderMinutesBefore, 15);
    });

    test('rejects invalid format, unsupported version, and broken links', () {
      expect(
        () => PlannerBackup.parseJson('not json'),
        throwsA(isA<PlannerBackupException>()),
      );

      final wrongFormat = validJson()..['format'] = 'other.app';
      expect(
        () => PlannerBackup.parseJson(jsonEncode(wrongFormat)),
        throwsA(isA<PlannerBackupException>()),
      );

      final wrongVersion = validJson()..['version'] = 99;
      expect(
        () => PlannerBackup.parseJson(jsonEncode(wrongVersion)),
        throwsA(isA<PlannerBackupException>()),
      );

      final unknownSubject = validJson();
      ((unknownSubject['tasks'] as List).single as Map)['subjectId'] = 999;
      expect(
        () => PlannerBackup.parseJson(jsonEncode(unknownSubject)),
        throwsA(isA<PlannerBackupException>()),
      );

      final badScheduleTime = validJson();
      ((badScheduleTime['schedules'] as List).single as Map)['endMinutes'] =
          500;
      expect(
        () => PlannerBackup.parseJson(jsonEncode(badScheduleTime)),
        throwsA(isA<PlannerBackupException>()),
      );

      final duplicateGroupName = validJson();
      (duplicateGroupName['subjects'] as List).add({'id': 2, 'name': 'math'});
      expect(
        () => PlannerBackup.parseJson(jsonEncode(duplicateGroupName)),
        throwsA(isA<PlannerBackupException>()),
      );
    });
  });

  test('Restores a repeating task and its original monthly day', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final tasks = DriftTaskRepository(database);
    final backups = DriftBackupRepository(database);
    final year = DateTime.now().year + 1;
    final first = await tasks.createTask(
      TaskDraft(
        title: 'Check progress',
        dueAt: DateTime(year, 1, 31),
        repeat: TaskRepeat.monthly,
      ),
    );
    final next = (await tasks.setCompleted(first, true))!;
    final backup = await backups.exportBackup();
    final parsed = PlannerBackup.parseJson(backup.toJsonString());
    await backups.restoreBackup(parsed);
    expect((await tasks.getTask(first))!.isCompleted, isTrue);
    expect((await tasks.getTask(next))!.repeatDay, 31);
    final march = (await tasks.setCompleted(next, true))!;
    expect((await tasks.getTask(march))!.dueAt, DateTime(year, 3, 31));
  });

  group('DriftBackupRepository', () {
    test(
      'exports all planner records without credentials and restores cleanly',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        final organization = DriftOrganizationRepository(db);
        final tasks = DriftTaskRepository(db);
        final schedules = DriftScheduleRepository(db);
        final backupRepo = DriftBackupRepository(db);

        final mathId = await organization.create(
          OrganizationKind.subject,
          'Math',
        );
        final schoolId = await organization.create(
          OrganizationKind.folder,
          'School',
        );
        final examId = await organization.create(
          OrganizationKind.label,
          'Exam',
        );

        final manualTaskId = await tasks.createTask(
          TaskDraft(
            title: 'Study Calculus',
            notes: 'Chapters 1-3',
            dueAt: DateTime(2026, 11, 26, 20, 0),
            priority: TaskPriority.high,
            subjectId: mathId,
            folderId: schoolId,
            labelIds: [examId],
            reminderMinutesBefore: 60,
          ),
        );
        await tasks.setCompleted(manualTaskId, true);

        await tasks.syncBrightspaceCoursework('https://lms.example.edu', [
          BrightspaceCourseworkItem(
            courseId: 'c1',
            courseName: 'Algorithms',
            itemId: 'a1',
            kind: BrightspaceItemKind.assignment,
            title: 'Graph Lab',
            notes: 'Upload the source code.',
            dueAt: DateTime(2026, 11, 28, 23, 59),
            completedAt: DateTime(2026, 11, 22, 8),
          ),
        ], DateTime(2026, 11, 23, 8, 0));

        await schedules.createSchedules([
          ClassScheduleDraft(
            subjectId: mathId,
            day: Weekday.monday,
            startMinutes: 9 * 60,
            endMinutes: 10 * 60 + 30,
            location: 'Room 101',
            reminderMinutesBefore: 15,
          ),
        ]);

        final exported = await backupRepo.exportBackup(
          exportedAt: DateTime(2026, 11, 23, 10, 0),
        );
        final json = exported.toJsonString();

        // Security NFR: session credentials are never present in exported backups.
        expect(json, isNot(contains('d2lSessionVal')));
        expect(json, isNot(contains('d2lSecureSessionVal')));

        // Mutate current DB with completely different temporary data.
        await tasks.createTask(
          const TaskDraft(title: 'Temporary Unrelated Task'),
        );
        await organization.create(OrganizationKind.folder, 'Temporary Folder');

        final parsed = PlannerBackup.parseJson(json);
        expect(
          parsed.tasks
              .singleWhere((task) => task.title == 'Graph Lab')
              .brightspaceSourceNotes,
          'Upload the source code.',
        );
        final result = await backupRepo.restoreBackup(parsed);
        expect(result.taskCount, 2);
        expect(result.scheduleCount, 1);
        expect(result.groupCount, 4); // Math, Algorithms, School, Exam

        final restoredTasks = await tasks.watchTasks().first;
        expect(restoredTasks, hasLength(2));
        final restoredManual = restoredTasks.singleWhere(
          (t) => t.title == 'Study Calculus',
        );
        expect(restoredManual.isCompleted, isTrue);
        expect(restoredManual.reminderMinutesBefore, 60);
        expect(restoredManual.subjectId, mathId);
        expect(restoredManual.folderId, schoolId);
        expect(restoredManual.labelIds, [examId]);

        final restoredBs = restoredTasks.singleWhere(
          (t) => t.title == 'Graph Lab',
        );
        expect(restoredBs.brightspaceOrigin, 'https://lms.example.edu');
        expect(restoredBs.isCompleted, isTrue);
        expect(restoredBs.completedAt, DateTime(2026, 11, 22, 8));

        final restoredSchedules = await schedules.watchSchedules().first;
        expect(restoredSchedules, hasLength(1));
        expect(restoredSchedules.single.subjectName, 'Math');
        expect(restoredSchedules.single.reminderMinutesBefore, 15);
        expect(restoredSchedules.single.location, 'Room 101');

        final restoredCatalog = await organization.watchCatalog().first;
        expect(
          restoredCatalog.ofKind(OrganizationKind.folder).single.name,
          'School',
        );
      },
    );

    test('merges backup records without overwriting local items and preserves doAt', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final organization = DriftOrganizationRepository(db);
      final tasks = DriftTaskRepository(db);
      final schedules = DriftScheduleRepository(db);
      final backupRepo = DriftBackupRepository(db);

      final mathId = await organization.create(
        OrganizationKind.subject,
        'Math',
      );
      await tasks.createTask(
        TaskDraft(
          title: 'Existing Local Task',
          dueAt: DateTime(2026, 11, 28, 23, 59),
          doAt: DateTime(2026, 11, 26),
          subjectId: mathId,
        ),
      );
      await schedules.createSchedules([
        ClassScheduleDraft(
          subjectId: mathId,
          day: Weekday.monday,
          startMinutes: 9 * 60,
          endMinutes: 10 * 60,
        ),
      ]);

      final backup = PlannerBackup(
        exportedAt: DateTime(2026, 11, 25),
        subjects: const [
          OrganizationItem(
            id: 10,
            name: 'math',
            kind: OrganizationKind.subject,
          ),
          OrganizationItem(
            id: 11,
            name: 'Physics',
            kind: OrganizationKind.subject,
          ),
        ],
        folders: const [],
        labels: const [],
        tasks: [
          BackupTaskRecord(
            id: 1,
            title: 'Existing Local Task',
            notes: '',
            dueAt: DateTime(2026, 11, 28, 23, 59),
            doAt: DateTime(2026, 11, 26),
            priority: TaskPriority.medium,
            isCompleted: false,
            createdAt: DateTime(2026, 11, 20),
            updatedAt: DateTime(2026, 11, 20),
            completedAt: null,
            subjectId: 10,
            folderId: null,
            labelIds: const [],
            reminderMinutesBefore: null,
          ),
          BackupTaskRecord(
            id: 2,
            title: 'Imported Physics Lab',
            notes: 'Bring calculator',
            dueAt: DateTime(2026, 11, 30, 17),
            doAt: DateTime(2026, 11, 29),
            priority: TaskPriority.high,
            isCompleted: false,
            createdAt: DateTime(2026, 11, 21),
            updatedAt: DateTime(2026, 11, 21),
            completedAt: null,
            subjectId: 11,
            folderId: null,
            labelIds: const [],
            reminderMinutesBefore: 30,
          ),
        ],
        schedules: [
          BackupScheduleRecord(
            id: 1,
            subjectId: 10,
            dayOfWeek: 1,
            startMinutes: 9 * 60,
            endMinutes: 10 * 60,
            location: '',
            reminderMinutesBefore: null,
            createdAt: DateTime(2026, 11, 20),
            updatedAt: DateTime(2026, 11, 20),
          ),
          BackupScheduleRecord(
            id: 2,
            subjectId: 11,
            dayOfWeek: 3,
            startMinutes: 13 * 60,
            endMinutes: 14 * 60 + 30,
            location: 'Lab 2',
            reminderMinutesBefore: 15,
            createdAt: DateTime(2026, 11, 21),
            updatedAt: DateTime(2026, 11, 21),
          ),
        ],
      );

      final parsed = PlannerBackup.parseJson(backup.toJsonString());
      final merged = await backupRepo.restoreBackup(
        parsed,
        mode: BackupRestoreMode.merge,
      );
      expect(merged.groupCount, 1); // Only Physics added; math reused.
      expect(merged.taskCount, 1); // Duplicate local task skipped.
      expect(merged.scheduleCount, 1); // Duplicate Monday schedule skipped.

      final allTasks = await tasks.watchTasks().first;
      expect(allTasks, hasLength(2));
      final imported = allTasks.singleWhere(
        (t) => t.title == 'Imported Physics Lab',
      );
      expect(imported.doAt, DateTime(2026, 11, 29));
      expect(imported.reminderMinutesBefore, 30);

      final allSchedules = await schedules.watchSchedules().first;
      expect(allSchedules, hasLength(2));
      expect(
        allSchedules.map((s) => s.subjectName),
        containsAll(['Math', 'Physics']),
      );
    });
  });
}
