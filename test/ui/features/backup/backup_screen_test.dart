import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskspace/app/app.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/app/router.dart';
import 'package:taskspace/data/repositories/brightspace_repository.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/task_organization.dart';

import '../../../support/brightspace_fakes.dart';
import '../../../support/fake_backup_services.dart';
import '../../../support/fake_home_widget_updater.dart';
import '../../../support/fake_reminder_scheduler.dart';
import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_schedule_repository.dart';
import '../../../support/memory_task_repository.dart';

void main() {
  late MemoryTaskRepository tasks;
  late MemoryOrganizationRepository organization;
  late MemoryScheduleRepository schedules;
  late MemoryBackupRepository backupRepository;
  late FakeBackupFileService fileService;
  late FakeBrightspaceApi api;
  late BrightspaceRepository brightspace;
  late FakeReminderScheduler reminderScheduler;
  late FakeHomeWidgetUpdater widgetUpdater;

  setUp(() {
    tasks = MemoryTaskRepository();
    organization = MemoryOrganizationRepository();
    schedules = MemoryScheduleRepository(organization);
    backupRepository = MemoryBackupRepository(
      tasks: tasks,
      organization: organization,
      schedules: schedules,
    );
    fileService = FakeBackupFileService();
    api = FakeBrightspaceApi();
    brightspace = BrightspaceRepository(
      api: api,
      storage: MemoryBrightspaceStorage(),
    );
    reminderScheduler = FakeReminderScheduler();
    widgetUpdater = FakeHomeWidgetUpdater();
  });

  tearDown(() async {
    api.close();
    await widgetUpdater.close();
    await schedules.close();
    await organization.close();
    await tasks.close();
  });

  Future<void> launchBackupScreen(
    WidgetTester tester, {
    bool largeText = false,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          organizationRepositoryProvider.overrideWithValue(organization),
          scheduleRepositoryProvider.overrideWithValue(schedules),
          backupRepositoryProvider.overrideWithValue(backupRepository),
          backupFileServiceProvider.overrideWithValue(fileService),
          brightspaceRepositoryProvider.overrideWithValue(brightspace),
          brightspaceSyncSchedulerProvider.overrideWithValue(
            FakeBrightspaceSyncScheduler(),
          ),
          reminderSchedulerProvider.overrideWithValue(reminderScheduler),
          homeWidgetUpdaterProvider.overrideWithValue(widgetUpdater),
        ],
        child: largeText
            ? const MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(2)),
                child: TaskspaceApp(),
              )
            : const TaskspaceApp(),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TaskspaceApp)),
    );
    container.read(routerProvider).push('/backup');
    await tester.pumpAndSettle();
  }

  Future<void> tapTarget(WidgetTester tester, Finder finder) async {
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Exports backup, rejects invalid JSON, and restores confirmed backup',
    (tester) async {
      final mathId = await organization.create(
        OrganizationKind.subject,
        'Math',
      );
      await tasks.createTask(
        TaskDraft(
          title: 'Original Task',
          dueAt: DateTime(2026, 11, 25, 23, 59),
          priority: TaskPriority.high,
          subjectId: mathId,
          reminderMinutesBefore: 30,
        ),
      );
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

      await launchBackupScreen(tester);
      expect(find.widgetWithText(AppBar, 'Backup and restore'), findsOneWidget);
      expect(find.text('1 tasks · 1 classes · 1 groups'), findsOneWidget);

      // Export backup.
      await tapTarget(
        tester,
        find.widgetWithText(FilledButton, 'Export backup'),
      );
      expect(fileService.savedFileName, startsWith('taskspace-backup-'));
      expect(fileService.savedFileName, endsWith('.json'));
      expect(fileService.savedContent, contains('Original Task'));
      expect(
        find.text('Exported 1 tasks, 1 classes, and 1 groups.'),
        findsOneWidget,
      );

      // Mutate planner data locally after export.
      await tasks.createTask(const TaskDraft(title: 'Temporary Task'));
      await tester.pumpAndSettle();
      expect(find.text('2 tasks · 1 classes · 1 groups'), findsOneWidget);

      // Invalid backup file shows an error without altering current data.
      fileService.nextPickContent = '{"format":"wrong"}';
      await tapTarget(tester, find.text('Choose backup file'));
      expect(
        find.text('This file is not a valid Taskspace backup.'),
        findsOneWidget,
      );
      expect(tasks.records, hasLength(2));

      // Valid backup file prompts for confirmation before replacing data.
      fileService.nextPickContent = fileService.savedContent;
      await tapTarget(tester, find.text('Choose backup file'));
      expect(find.text('Replace current data?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(tasks.records, hasLength(2));

      // Confirming restore replaces data and resyncs reminders & widgets.
      final resyncsBefore = reminderScheduler.resyncCount;
      await tapTarget(tester, find.text('Choose backup file'));
      await tester.tap(find.text('Restore backup'));
      await tester.pumpAndSettle();

      expect(
        find.text('Restored 1 tasks, 1 classes, and 1 groups.'),
        findsOneWidget,
      );
      expect(reminderScheduler.cancelledTaskIds.toSet(), {1, 2});
      expect(reminderScheduler.resyncCount, greaterThan(resyncsBefore));
      expect(widgetUpdater.updates, isNotEmpty);
      expect(tasks.records.values.map((t) => t.title), ['Original Task']);
      expect(schedules.records.values.single.subjectName, 'Math');
      expect(reminderScheduler.resyncCount, greaterThan(resyncsBefore));
      expect(widgetUpdater.updates, isNotEmpty);
    },
  );

  testWidgets('Backup screen fits a narrow screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await launchBackupScreen(tester, largeText: true);
    expect(find.widgetWithText(AppBar, 'Backup and restore'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
