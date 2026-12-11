import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/data/database/app_database.dart';
import 'package:taskspace/data/repositories/backup_repository.dart';
import 'package:taskspace/data/repositories/brightspace_repository.dart';
import 'package:taskspace/data/repositories/drift_organization_repository.dart';
import 'package:taskspace/data/repositories/drift_schedule_repository.dart';
import 'package:taskspace/data/repositories/drift_task_repository.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_backup.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/reminder.dart';
import 'package:taskspace/domain/models/task_organization.dart';
import 'package:taskspace/ui/features/backup/view_models/backup_providers.dart';

import '../../support/brightspace_fakes.dart';
import '../../support/fake_home_widget_updater.dart';
import '../../support/fake_reminder_scheduler.dart';
import '../../support/memory_preferences_repository.dart';

class _ThrowingHomeWidgetUpdater extends FakeHomeWidgetUpdater {
  @override
  Future<void> updateWidgets({
    required List<PlannerTask> tasks,
    required List<ClassScheduleEntry> schedules,
    OrganizationCatalog? catalog,
  }) async {
    throw StateError('Simulated widget update failure');
  }
}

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
        <String, dynamic>{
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

    test('maps legacy v1/v2 null reminders on dated tasks and classes to muted sentinel while preserving v2 recurrence and v3 tri-state values', () {
      final v1Payload = validJson()..['version'] = 1;
      ((v1Payload['tasks'] as List).single as Map)['reminderMinutesBefore'] =
          null;
      ((v1Payload['schedules'] as List).single
              as Map)['reminderMinutesBefore'] =
          null;
      final parsedV1 = PlannerBackup.parseJson(jsonEncode(v1Payload));
      expect(
        parsedV1.tasks.single.reminderMinutesBefore,
        reminderMutedSentinel,
      );
      expect(
        parsedV1.schedules.single.reminderMinutesBefore,
        reminderMutedSentinel,
      );

      final v2Payload = validJson()..['version'] = 2;
      ((v2Payload['tasks'] as List).single as Map)
        ..['reminderMinutesBefore'] = null
        ..['repeat'] = 'monthly'
        ..['repeatDay'] = 25;
      ((v2Payload['schedules'] as List).single
              as Map)['reminderMinutesBefore'] =
          null;
      final parsedV2 = PlannerBackup.parseJson(jsonEncode(v2Payload));
      expect(
        parsedV2.tasks.single.reminderMinutesBefore,
        reminderMutedSentinel,
      );
      expect(parsedV2.tasks.single.repeat, TaskRepeat.monthly);
      expect(parsedV2.tasks.single.repeatDay, 25);
      expect(
        parsedV2.schedules.single.reminderMinutesBefore,
        reminderMutedSentinel,
      );

      // v3 preserves null (default), -1 (muted, including undated tasks), and >= 0 (custom).
      final v3Payload = validJson()..['version'] = 3;
      v3Payload['tasks'] = [
        {
          ...((v3Payload['tasks'] as List).single as Map<String, dynamic>),
          'id': 10,
          'reminderMinutesBefore': null,
        },
        {
          ...((v3Payload['tasks'] as List).single as Map<String, dynamic>),
          'id': 11,
          'title': 'Undated Muted',
          'dueAt': null,
          'reminderMinutesBefore': reminderMutedSentinel,
        },
        {
          ...((v3Payload['tasks'] as List).single as Map<String, dynamic>),
          'id': 12,
          'title': 'Custom 30m',
          'reminderMinutesBefore': 30,
        },
      ];
      v3Payload['schedules'] = [
        {
          ...((v3Payload['schedules'] as List).single as Map<String, dynamic>),
          'id': 5,
          'reminderMinutesBefore': null,
        },
        {
          ...((v3Payload['schedules'] as List).single as Map<String, dynamic>),
          'id': 6,
          'dayOfWeek': 2,
          'reminderMinutesBefore': reminderMutedSentinel,
        },
      ];
      final parsedV3 = PlannerBackup.parseJson(jsonEncode(v3Payload));
      expect(parsedV3.tasks[0].reminderMinutesBefore, isNull);
      expect(parsedV3.tasks[1].reminderMinutesBefore, reminderMutedSentinel);
      expect(parsedV3.tasks[1].dueAt, isNull);
      expect(parsedV3.tasks[2].reminderMinutesBefore, 30);
      expect(parsedV3.schedules[0].reminderMinutesBefore, isNull);
      expect(
        parsedV3.schedules[1].reminderMinutesBefore,
        reminderMutedSentinel,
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

    test('BackupActions.restoreBackup Replace increments replaceEpoch, resets bound Brightspace folder IDs by live name, and isolates secure-storage failures', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final organization = DriftOrganizationRepository(db);
      final tasks = DriftTaskRepository(db);
      final schedules = DriftScheduleRepository(db);
      final backupRepo = DriftBackupRepository(db);
      final storage = MemoryBrightspaceStorage();
      final api = FakeBrightspaceApi();
      final brightspace = BrightspaceRepository(api: api, storage: storage);
      final reminders = FakeReminderScheduler();
      final widgets = FakeHomeWidgetUpdater();
      final prefs = MemoryPreferencesRepository();
      addTearDown(api.close);
      addTearDown(widgets.close);
      addTearDown(prefs.close);

      final folderId = await organization.create(
        OrganizationKind.folder,
        'Homework',
      );
      await brightspace.connect('https://school.example', testCredentials);
      await brightspace.setImportFolders(
        BrightspaceImportFolders(
          mode: BrightspaceImportFolderMode.byKind,
          assignments: BrightspaceFolderDestination.folder(
            id: folderId,
            name: 'Assignments',
          ),
          quizzes: const BrightspaceFolderDestination.inbox(),
          replaceEpoch: 0,
        ),
        replaceEpoch: 0,
      );

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          taskRepositoryProvider.overrideWithValue(tasks),
          organizationRepositoryProvider.overrideWithValue(organization),
          scheduleRepositoryProvider.overrideWithValue(schedules),
          backupRepositoryProvider.overrideWithValue(backupRepo),
          brightspaceRepositoryProvider.overrideWithValue(brightspace),
          reminderSchedulerProvider.overrideWithValue(reminders),
          homeWidgetUpdaterProvider.overrideWithValue(widgets),
          preferencesRepositoryProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      final backup = PlannerBackup(
        exportedAt: DateTime(2026, 12, 1),
        subjects: const [],
        folders: const [
          OrganizationItem(
            id: 1,
            name: 'Unrelated Backup Folder',
            kind: OrganizationKind.folder,
          ),
        ],
        labels: const [],
        tasks: const [],
        schedules: const [],
      );

      // 1. Normal Replace restore bumps epoch to 1 and converts bound folder
      // ID to autoDefault using its live pre-restore name ("Homework").
      final feedback = await container
          .read(backupActionsProvider.notifier)
          .restoreBackup(backup, mode: BackupRestoreMode.replace);
      expect(feedback.kind, BackupFeedbackKind.success);
      expect(await db.getBrightspaceReplaceEpoch(), 1);
      final afterFirst = (await brightspace.readAccount())!;
      expect(
        afterFirst.importFolders,
        const BrightspaceImportFolders(
          mode: BrightspaceImportFolderMode.byKind,
          assignments: BrightspaceFolderDestination.autoDefault('Homework'),
          quizzes: BrightspaceFolderDestination.inbox(),
          replaceEpoch: 1,
        ),
      );

      // 2. Bind folder ID 1 in epoch 1, then simulate a secure-storage write
      // failure during Replace restore: SQLite restore still succeeds, epoch
      // advances to 2, and reconcileWithEpoch(2) blocks the stale ID.
      await brightspace.setImportFolders(
        const BrightspaceImportFolders(
          mode: BrightspaceImportFolderMode.byKind,
          assignments: BrightspaceFolderDestination.folder(
            id: 1,
            name: 'Unrelated Backup Folder',
          ),
          quizzes: BrightspaceFolderDestination.autoDefault('Quizzes'),
          replaceEpoch: 1,
        ),
        replaceEpoch: 1,
      );
      storage.failWrites = true;
      final secondFeedback = await container
          .read(backupActionsProvider.notifier)
          .restoreBackup(backup, mode: BackupRestoreMode.replace);
      expect(secondFeedback.kind, BackupFeedbackKind.success);
      expect(await db.getBrightspaceReplaceEpoch(), 2);

      final staleStored = (await brightspace.readAccount())!;
      expect(staleStored.importFolders.replaceEpoch, 1);
      final reconciled = staleStored.importFolders.reconcileWithEpoch(2);
      expect(
        reconciled.assignments,
        const BrightspaceFolderDestination.inbox(),
      );
      expect(
        reconciled.quizzes,
        const BrightspaceFolderDestination.autoDefault('Quizzes'),
      );

      // 3. When storage recovers and a second Replace restore runs, the
      // mismatched epoch converts the stale binding straight to Inbox instead
      // of mapping reused ID 1 to whatever folder currently holds ID 1.
      storage.failWrites = false;
      final thirdFeedback = await container
          .read(backupActionsProvider.notifier)
          .restoreBackup(backup, mode: BackupRestoreMode.replace);
      expect(thirdFeedback.kind, BackupFeedbackKind.success);
      expect(await db.getBrightspaceReplaceEpoch(), 3);
      final afterThird = (await brightspace.readAccount())!;
      expect(
        afterThird.importFolders.assignments,
        const BrightspaceFolderDestination.inbox(),
      );
      expect(afterThird.importFolders.replaceEpoch, 3);
    });

    test('v3 backup round-trips tri-state reminders and BackupActions Replace/Merge reconcile via direct listTasks/listSchedules', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final organization = DriftOrganizationRepository(db);
      final tasks = DriftTaskRepository(db);
      final schedules = DriftScheduleRepository(db);
      final backupRepo = DriftBackupRepository(db);
      final storage = MemoryBrightspaceStorage();
      final api = FakeBrightspaceApi();
      final brightspace = BrightspaceRepository(api: api, storage: storage);
      final reminders = FakeReminderScheduler();
      final widgets = FakeHomeWidgetUpdater();
      final prefs = MemoryPreferencesRepository();
      addTearDown(api.close);
      addTearDown(widgets.close);
      addTearDown(prefs.close);

      final mathId = await organization.create(
        OrganizationKind.subject,
        'Math',
      );
      final futureDue = DateTime.now().add(const Duration(days: 6));

      final defaultTaskId = await tasks.createTask(
        TaskDraft(title: 'Default Task', dueAt: futureDue),
      );
      final mutedUndatedId = await tasks.createTask(
        const TaskDraft(
          title: 'Muted Undated Task',
          reminderMinutesBefore: reminderMutedSentinel,
        ),
      );
      final customTaskId = await tasks.createTask(
        TaskDraft(
          title: 'Custom Task',
          dueAt: futureDue,
          reminderMinutesBefore: 45,
        ),
      );
      await schedules.createSchedules([
        ClassScheduleDraft(
          subjectId: mathId,
          day: Weekday.monday,
          startMinutes: 9 * 60,
          endMinutes: 10 * 60,
          reminderMinutesBefore: null,
        ),
        ClassScheduleDraft(
          subjectId: mathId,
          day: Weekday.tuesday,
          startMinutes: 10 * 60,
          endMinutes: 11 * 60,
          reminderMinutesBefore: reminderMutedSentinel,
        ),
      ]);

      // Export v3 backup and verify round-trip of null, -1 (even undated), and custom.
      final exported = await backupRepo.exportBackup();
      final parsed = PlannerBackup.parseJson(exported.toJsonString());
      expect(
        parsed.tasks
            .singleWhere((t) => t.id == defaultTaskId)
            .reminderMinutesBefore,
        isNull,
      );
      expect(
        parsed.tasks
            .singleWhere((t) => t.id == mutedUndatedId)
            .reminderMinutesBefore,
        reminderMutedSentinel,
      );
      expect(
        parsed.tasks
            .singleWhere((t) => t.id == customTaskId)
            .reminderMinutesBefore,
        45,
      );

      // Simulate a background-inserted row directly in SQLite before Replace restore.
      final bgTaskId = await DriftTaskRepository(db).createTask(
        TaskDraft(title: 'Background WorkManager Task', dueAt: futureDue),
      );

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          taskRepositoryProvider.overrideWithValue(tasks),
          organizationRepositoryProvider.overrideWithValue(organization),
          scheduleRepositoryProvider.overrideWithValue(schedules),
          backupRepositoryProvider.overrideWithValue(backupRepo),
          brightspaceRepositoryProvider.overrideWithValue(brightspace),
          reminderSchedulerProvider.overrideWithValue(reminders),
          homeWidgetUpdaterProvider.overrideWithValue(widgets),
          preferencesRepositoryProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      // Replace restore captures pre-Replace IDs via direct listTasks() (seeing bgTaskId)
      // and schedules restored tasks with defaultTaskReminderMinutes.
      final replaceFeedback = await container
          .read(backupActionsProvider.notifier)
          .restoreBackup(parsed, mode: BackupRestoreMode.replace);
      expect(replaceFeedback.kind, BackupFeedbackKind.success);
      expect(reminders.cancelledTaskIds, contains(bgTaskId));
      expect(reminders.activeTaskOffsets, {
        defaultTaskId: defaultTaskReminderMinutes,
        customTaskId: 45,
      });

      final restoredTasks = await tasks.listTasks();
      expect(
        restoredTasks
            .singleWhere((t) => t.title == 'Muted Undated Task')
            .reminderMinutesBefore,
        reminderMutedSentinel,
      );

      // Merge restore adds a new task and schedules it using defaultTaskReminderMinutes.
      final mergeBackup = PlannerBackup(
        exportedAt: DateTime.now(),
        subjects: const [],
        folders: const [],
        labels: const [],
        tasks: [
          BackupTaskRecord(
            id: 99,
            title: 'Merged Default Task',
            notes: '',
            dueAt: futureDue,
            priority: TaskPriority.medium,
            isCompleted: false,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
            completedAt: null,
            subjectId: null,
            folderId: null,
            labelIds: const [],
            reminderMinutesBefore: null,
          ),
        ],
        schedules: const [],
      );
      final mergeFeedback = await container
          .read(backupActionsProvider.notifier)
          .restoreBackup(mergeBackup, mode: BackupRestoreMode.merge);
      expect(mergeFeedback.kind, BackupFeedbackKind.success);
      final mergedTask = (await tasks.listTasks()).singleWhere(
        (t) => t.title == 'Merged Default Task',
      );
      expect(
        reminders.activeTaskOffsets[mergedTask.id],
        defaultTaskReminderMinutes,
      );
    });

    test('BackupActions.restoreBackup still succeeds when post-commit widget update throws', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final organization = DriftOrganizationRepository(db);
      final tasks = DriftTaskRepository(db);
      final schedules = DriftScheduleRepository(db);
      final backupRepo = DriftBackupRepository(db);
      final api = FakeBrightspaceApi();
      final brightspace = BrightspaceRepository(
        api: api,
        storage: MemoryBrightspaceStorage(),
      );
      final reminders = FakeReminderScheduler();
      final throwingWidgets = _ThrowingHomeWidgetUpdater();
      final prefs = MemoryPreferencesRepository();
      addTearDown(api.close);
      addTearDown(throwingWidgets.close);
      addTearDown(prefs.close);

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          taskRepositoryProvider.overrideWithValue(tasks),
          organizationRepositoryProvider.overrideWithValue(organization),
          scheduleRepositoryProvider.overrideWithValue(schedules),
          backupRepositoryProvider.overrideWithValue(backupRepo),
          brightspaceRepositoryProvider.overrideWithValue(brightspace),
          reminderSchedulerProvider.overrideWithValue(reminders),
          homeWidgetUpdaterProvider.overrideWithValue(throwingWidgets),
          preferencesRepositoryProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      final backup = PlannerBackup(
        exportedAt: DateTime(2026, 12, 11),
        subjects: const [],
        folders: const [],
        labels: const [],
        tasks: [
          BackupTaskRecord(
            id: 1,
            title: 'Restored Task',
            notes: '',
            dueAt: null,
            priority: TaskPriority.medium,
            isCompleted: false,
            createdAt: DateTime(2026, 12, 11),
            updatedAt: DateTime(2026, 12, 11),
            completedAt: null,
            subjectId: null,
            folderId: null,
            labelIds: const [],
            reminderMinutesBefore: null,
          ),
        ],
        schedules: const [],
      );

      final feedback = await container
          .read(backupActionsProvider.notifier)
          .restoreBackup(backup, mode: BackupRestoreMode.replace);

      expect(feedback.kind, BackupFeedbackKind.success);
      expect((await tasks.listTasks()).map((t) => t.title), ['Restored Task']);
    });
  });
}
