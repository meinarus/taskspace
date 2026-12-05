import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/data/services/reminder_scheduler.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/reminder.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../support/fake_reminder_scheduler.dart';

void main() {
  test(
    'Task, task-deadline, class, and reconnect notification IDs never collide',
    () {
      final ids = <int>{brightspaceReconnectNotificationId};
      for (var i = 1; i <= 100; i++) {
        final taskId = taskNotificationId(i);
        final deadlineId = taskDeadlineNotificationId(i);
        final classId = scheduleNotificationId(i);
        expect(taskId, greaterThanOrEqualTo(0));
        expect(deadlineId, greaterThanOrEqualTo(0));
        expect(classId, greaterThanOrEqualTo(0));
        expect(ids.add(taskId), isTrue);
        expect(ids.add(deadlineId), isTrue);
        expect(ids.add(classId), isTrue);
      }
    },
  );

  test(
    'computeTaskReminderTime handles due dates, completion, and past times',
    () {
      final now = DateTime(2026, 11, 22, 10, 0);
      final base = PlannerTask(
        id: 1,
        title: 'Lab 5',
        notes: '',
        dueAt: DateTime(2026, 11, 22, 12, 0),
        priority: TaskPriority.medium,
        isCompleted: false,
        createdAt: now,
        updatedAt: now,
        completedAt: null,
        reminderMinutesBefore: 30,
      );

      expect(
        computeTaskReminderTime(base, now),
        DateTime(2026, 11, 22, 11, 30),
      );

      final completed = PlannerTask(
        id: 1,
        title: 'Lab 5',
        notes: '',
        dueAt: base.dueAt,
        priority: TaskPriority.medium,
        isCompleted: true,
        createdAt: now,
        updatedAt: now,
        completedAt: now,
        reminderMinutesBefore: 30,
      );
      expect(computeTaskReminderTime(completed, now), isNull);

      final pastReminder = PlannerTask(
        id: 1,
        title: 'Lab 5',
        notes: '',
        dueAt: DateTime(2026, 11, 22, 10, 15),
        priority: TaskPriority.medium,
        isCompleted: false,
        createdAt: now,
        updatedAt: now,
        completedAt: null,
        reminderMinutesBefore: 30,
      );
      expect(computeTaskReminderTime(pastReminder, now), isNull);

      final noDeadline = PlannerTask(
        id: 1,
        title: 'Lab 5',
        notes: '',
        dueAt: null,
        priority: TaskPriority.medium,
        isCompleted: false,
        createdAt: now,
        updatedAt: now,
        completedAt: null,
        reminderMinutesBefore: 30,
      );
      expect(computeTaskReminderTime(noDeadline, now), isNull);
    },
  );

  test('computeNextClassReminderTime schedules next weekly occurrence including midnight wrap', () {
    final nowSunday = DateTime(2026, 11, 22, 23, 40); // Sunday 11:40 PM
    final earlyMondayClass = ClassScheduleEntry(
      id: 1,
      subjectId: 1,
      subjectName: 'Algorithms',
      day: Weekday.monday,
      startMinutes: 5, // Monday 12:05 AM
      endMinutes: 65,
      location: 'Room 101',
      reminderMinutesBefore: 15,
      createdAt: nowSunday,
      updatedAt: nowSunday,
    );
    expect(
      computeNextClassReminderTime(earlyMondayClass, nowSunday),
      DateTime(2026, 11, 22, 23, 50),
    );

    final laterSunday = DateTime(2026, 11, 22, 23, 55);
    expect(
      computeNextClassReminderTime(earlyMondayClass, laterSunday),
      DateTime(2026, 11, 29, 23, 50),
    );
  });

  test('formatReminderOffset formats presets and muted sentinel clearly', () {
    expect(formatReminderOffset(reminderMutedSentinel), 'Off');
    expect(formatReminderOffset(null), 'No reminder');
    expect(formatReminderOffset(0), 'At deadline');
    expect(
      formatReminderOffset(0, atZeroLabel: 'At class time'),
      'At class time',
    );
    expect(formatReminderOffset(15), '15 minutes before');
    expect(formatReminderOffset(60), '1 hour before');
    expect(formatReminderOffset(1440), '1 day before');
    expect(formatReminderOffset(2880), '2 days before');
    expect(formatReminderOffset(10080), '1 week before');
    expect(formatTaskReminderSchedule(0), 'At deadline only');
    expect(formatTaskReminderSchedule(1440), '1 day before + at deadline');
    expect(formatTaskReminderSchedule(10080), '1 week before + at deadline');
  });

  test('default resolution, mute sentinel, and notification body offsets behave consistently', () {
    final now = DateTime(2026, 11, 22, 10, 0);
    final due = DateTime(2026, 11, 24, 12, 0);

    expect(resolveEffectiveReminderMinutes(null, 1440), 1440);
    expect(resolveEffectiveReminderMinutes(null, null), isNull);
    expect(
      resolveEffectiveReminderMinutes(reminderMutedSentinel, 1440),
      isNull,
    );
    expect(resolveEffectiveReminderMinutes(15, 1440), 15);
    expect(resolveEffectiveReminderMinutes(15, null), 15);

    // Notification body text formats the resolved effective offset, never raw null.
    expect(
      formatReminderOffset(resolveEffectiveReminderMinutes(null, 1440)),
      '1 day before',
    );
    expect(
      formatReminderOffset(
        resolveEffectiveReminderMinutes(null, 15),
        atZeroLabel: 'At class time',
      ),
      '15 minutes before',
    );

    final inheritedTask = PlannerTask(
      id: 1,
      title: 'Essay',
      notes: '',
      dueAt: due,
      priority: TaskPriority.medium,
      isCompleted: false,
      createdAt: now,
      updatedAt: now,
      completedAt: null,
      reminderMinutesBefore: null,
    );
    expect(
      computeTaskReminderTime(inheritedTask, now, defaultMinutesBefore: 1440),
      DateTime(2026, 11, 23, 12, 0),
    );
    // When default early reminder is None (null), tasks still alert at deadline.
    expect(
      computeTaskReminderTime(inheritedTask, now, defaultMinutesBefore: null),
      due,
    );

    final mutedTask = PlannerTask(
      id: 2,
      title: 'Muted Essay',
      notes: '',
      dueAt: due,
      priority: TaskPriority.medium,
      isCompleted: false,
      createdAt: now,
      updatedAt: now,
      completedAt: null,
      reminderMinutesBefore: reminderMutedSentinel,
    );
    expect(
      computeTaskReminderTime(mutedTask, now, defaultMinutesBefore: 1440),
      isNull,
    );

    final inheritedClass = ClassScheduleEntry(
      id: 10,
      subjectId: 1,
      subjectName: 'Algorithms',
      day: Weekday.monday,
      startMinutes: 9 * 60,
      endMinutes: 10 * 60,
      location: 'Room 101',
      reminderMinutesBefore: null,
      createdAt: now,
      updatedAt: now,
    );
    expect(
      computeNextClassReminderTime(
        inheritedClass,
        now,
        defaultMinutesBefore: 15,
      ),
      DateTime(2026, 11, 23, 8, 45),
    );
    expect(
      computeNextClassReminderTime(
        inheritedClass,
        now,
        defaultMinutesBefore: null,
      ),
      isNull,
    );

    final mutedClass = ClassScheduleEntry(
      id: 11,
      subjectId: 1,
      subjectName: 'Muted Lab',
      day: Weekday.monday,
      startMinutes: 9 * 60,
      endMinutes: 10 * 60,
      location: 'Room 102',
      reminderMinutesBefore: reminderMutedSentinel,
      createdAt: now,
      updatedAt: now,
    );
    expect(
      computeNextClassReminderTime(mutedClass, now, defaultMinutesBefore: 15),
      isNull,
    );
  });

  test('resyncAll cancels inherited items on Manual only while preserving custom overrides, and cancels all when category is disabled', () async {
    final now = DateTime.now();
    final futureDue = now.add(const Duration(days: 5));
    final scheduler = FakeReminderScheduler();

    final inheritedTask = PlannerTask(
      id: 1,
      title: 'Inherited Task',
      notes: '',
      dueAt: futureDue,
      priority: TaskPriority.medium,
      isCompleted: false,
      createdAt: now,
      updatedAt: now,
      completedAt: null,
      reminderMinutesBefore: null,
    );
    final customTask = PlannerTask(
      id: 2,
      title: 'Custom Task',
      notes: '',
      dueAt: futureDue,
      priority: TaskPriority.medium,
      isCompleted: false,
      createdAt: now,
      updatedAt: now,
      completedAt: null,
      reminderMinutesBefore: 60,
    );
    final mutedTask = PlannerTask(
      id: 3,
      title: 'Muted Task',
      notes: '',
      dueAt: futureDue,
      priority: TaskPriority.medium,
      isCompleted: false,
      createdAt: now,
      updatedAt: now,
      completedAt: null,
      reminderMinutesBefore: reminderMutedSentinel,
    );

    final inheritedClass = ClassScheduleEntry(
      id: 10,
      subjectId: 1,
      subjectName: 'Math',
      day: Weekday.monday,
      startMinutes: 9 * 60,
      endMinutes: 10 * 60,
      location: '',
      reminderMinutesBefore: null,
      createdAt: now,
      updatedAt: now,
    );
    final customClass = ClassScheduleEntry(
      id: 11,
      subjectId: 1,
      subjectName: 'Physics',
      day: Weekday.tuesday,
      startMinutes: 10 * 60,
      endMinutes: 11 * 60,
      location: '',
      reminderMinutesBefore: 30,
      createdAt: now,
      updatedAt: now,
    );

    final tasks = [inheritedTask, customTask, mutedTask];
    final schedules = [inheritedClass, customClass];

    // 1. Defaults active: inherited + custom scheduled; muted cancelled.
    await scheduler.resyncAll(
      tasks: tasks,
      schedules: schedules,
      taskRemindersEnabled: true,
      classRemindersEnabled: true,
      defaultTaskMinutes: 1440,
      defaultClassMinutes: 15,
    );
    expect(scheduler.activeTaskOffsets, {1: 1440, 2: 60});
    expect(scheduler.activeScheduleOffsets, {10: 15, 11: 30});
    expect(scheduler.cancelledTaskIds, contains(3));

    // 2. Switching task default early reminder to None (null) keeps inherited
    // tasks alerting at deadline (0) without secondary slot, while switching
    // class default to Manual only (null) cancels inherited class (10).
    scheduler.cancelledTaskIds.clear();
    scheduler.cancelledScheduleIds.clear();
    await scheduler.resyncAll(
      tasks: tasks,
      schedules: schedules,
      taskRemindersEnabled: true,
      classRemindersEnabled: true,
      defaultTaskMinutes: null,
      defaultClassMinutes: null,
    );
    expect(scheduler.activeTaskOffsets, {1: 0, 2: 60});
    expect(scheduler.activeTaskDeadlineIds, {2});
    expect(scheduler.activeScheduleOffsets, {11: 30});
    expect(scheduler.cancelledTaskIds, contains(3));
    expect(scheduler.cancelledTaskIds, isNot(contains(2)));
    expect(scheduler.cancelledScheduleIds, contains(10));
    expect(scheduler.cancelledScheduleIds, isNot(contains(11)));

    // 3. Disabling category switches cancels BOTH inherited and custom.
    scheduler.cancelledTaskIds.clear();
    scheduler.cancelledScheduleIds.clear();
    await scheduler.resyncAll(
      tasks: tasks,
      schedules: schedules,
      taskRemindersEnabled: false,
      classRemindersEnabled: false,
      defaultTaskMinutes: 1440,
      defaultClassMinutes: 15,
    );
    expect(scheduler.activeTaskOffsets, isEmpty);
    expect(scheduler.activeTaskDeadlineIds, isEmpty);
    expect(scheduler.activeScheduleOffsets, isEmpty);
    expect(scheduler.cancelledTaskIds, containsAll([1, 2, 3]));
    expect(scheduler.cancelledScheduleIds, containsAll([10, 11]));
  });

  test('Apple Reminders model fires early + deadline alerts, covers late tasks, dedupes At deadline only, and respects mute and None early default', () async {
    final now = DateTime(2026, 12, 1, 10, 0);
    final scheduler = FakeReminderScheduler(clock: () => now);

    final futureDefaultTask = PlannerTask(
      id: 1,
      title: 'Essay',
      notes: '',
      dueAt: now.add(const Duration(days: 3)),
      priority: TaskPriority.medium,
      isCompleted: false,
      createdAt: now,
      updatedAt: now,
      completedAt: null,
      reminderMinutesBefore: null,
    );
    final lateDefaultTask = PlannerTask(
      id: 2,
      title: 'Same-day Homework',
      notes: '',
      dueAt: now.add(const Duration(hours: 6)),
      priority: TaskPriority.medium,
      isCompleted: false,
      createdAt: now,
      updatedAt: now,
      completedAt: null,
      reminderMinutesBefore: null,
    );
    final atDeadlineTask = PlannerTask(
      id: 3,
      title: 'Zero Offset Task',
      notes: '',
      dueAt: now.add(const Duration(days: 2)),
      priority: TaskPriority.medium,
      isCompleted: false,
      createdAt: now,
      updatedAt: now,
      completedAt: null,
      reminderMinutesBefore: 0,
    );
    final mutedTask = PlannerTask(
      id: 4,
      title: 'Muted Task',
      notes: '',
      dueAt: now.add(const Duration(days: 2)),
      priority: TaskPriority.medium,
      isCompleted: false,
      createdAt: now,
      updatedAt: now,
      completedAt: null,
      reminderMinutesBefore: reminderMutedSentinel,
    );
    final customTask = PlannerTask(
      id: 5,
      title: 'Custom 1h Task',
      notes: '',
      dueAt: now.add(const Duration(days: 2)),
      priority: TaskPriority.medium,
      isCompleted: false,
      createdAt: now,
      updatedAt: now,
      completedAt: null,
      reminderMinutesBefore: 60,
    );

    expect(
      computeTaskDeadlineReminderTime(
        futureDefaultTask,
        now,
        defaultMinutesBefore: 1440,
      ),
      futureDefaultTask.dueAt,
    );
    expect(
      computeTaskDeadlineReminderTime(
        lateDefaultTask,
        now,
        defaultMinutesBefore: 1440,
      ),
      lateDefaultTask.dueAt,
    );
    // Deduped when effective offset is 0 (At deadline only or default None).
    expect(
      computeTaskDeadlineReminderTime(
        atDeadlineTask,
        now,
        defaultMinutesBefore: 1440,
      ),
      isNull,
    );
    expect(
      computeTaskDeadlineReminderTime(
        futureDefaultTask,
        now,
        defaultMinutesBefore: null,
      ),
      isNull,
    );
    expect(
      computeTaskDeadlineReminderTime(
        mutedTask,
        now,
        defaultMinutesBefore: 1440,
      ),
      isNull,
    );

    final allTasks = [
      futureDefaultTask,
      lateDefaultTask,
      atDeadlineTask,
      mutedTask,
      customTask,
    ];

    // 1. Default early reminder = 1 day (1440):
    // - id 1: 1 day early + at deadline
    // - id 2 (due in 6h): early time passed (skipped), still fires at deadline
    // - id 3 (At deadline only): primary at deadline (0), secondary deduped
    // - id 4 (Muted): zero alerts
    // - id 5 (Custom 1h): 1h early + at deadline
    await scheduler.resyncAll(
      tasks: allTasks,
      schedules: const [],
      defaultTaskMinutes: 1440,
    );
    expect(scheduler.activeTaskOffsets, {1: 1440, 3: 0, 5: 60});
    expect(scheduler.activeTaskDeadlineIds, {1, 2, 5});

    // 2. Default early reminder = None (null):
    // - id 1 & id 2: single alert at deadline (0), secondary deduped
    // - id 3: single alert at deadline (0)
    // - id 4: muted (zero alerts)
    // - id 5: keeps custom 1h early + at deadline
    await scheduler.resyncAll(
      tasks: allTasks,
      schedules: const [],
      defaultTaskMinutes: null,
    );
    expect(scheduler.activeTaskOffsets, {1: 0, 2: 0, 3: 0, 5: 60});
    expect(scheduler.activeTaskDeadlineIds, {5});
  });

  test('Routine resyncAll (cancelUnscheduled: false) preserves slightly overdue pending alarms while still cancelling completed, muted, or disabled tasks', () async {
    final now = DateTime(2026, 12, 1, 10, 5);
    final scheduler = FakeReminderScheduler(clock: () => now);
    final slightlyOverdueTask = PlannerTask(
      id: 1,
      title: 'Delayed Inexact Task',
      notes: '',
      dueAt: now.subtract(const Duration(minutes: 3)),
      priority: TaskPriority.medium,
      isCompleted: false,
      createdAt: now.subtract(const Duration(days: 1)),
      updatedAt: now.subtract(const Duration(days: 1)),
      completedAt: null,
      reminderMinutesBefore: null,
    );
    final completedTask = PlannerTask(
      id: 2,
      title: 'Finished Task',
      notes: '',
      dueAt: now.add(const Duration(days: 1)),
      priority: TaskPriority.medium,
      isCompleted: true,
      createdAt: now.subtract(const Duration(days: 1)),
      updatedAt: now,
      completedAt: now,
      reminderMinutesBefore: null,
    );
    final mutedTask = PlannerTask(
      id: 3,
      title: 'Muted Task',
      notes: '',
      dueAt: now.add(const Duration(days: 1)),
      priority: TaskPriority.medium,
      isCompleted: false,
      createdAt: now.subtract(const Duration(days: 1)),
      updatedAt: now,
      completedAt: null,
      reminderMinutesBefore: reminderMutedSentinel,
    );

    await scheduler.resyncAll(
      tasks: [slightlyOverdueTask, completedTask, mutedTask],
      schedules: const [],
      defaultTaskMinutes: 1440,
      cancelUnscheduled: false,
    );
    expect(scheduler.cancelledTaskIds, isNot(contains(1)));
    expect(scheduler.cancelledTaskIds, containsAll([2, 3]));

    // Disabling Task reminders cancels everything even when cancelUnscheduled is false.
    scheduler.cancelledTaskIds.clear();
    await scheduler.resyncAll(
      tasks: [slightlyOverdueTask],
      schedules: const [],
      taskRemindersEnabled: false,
      cancelUnscheduled: false,
    );
    expect(scheduler.cancelledTaskIds, contains(1));
  });

  test('resolveLocalLocation prefers platform IANA zone and avoids Antarctica/Casey', () {
    tz_data.initializeTimeZones();
    final now = DateTime.utc(2026, 12, 5, 12, 0);

    final manila = LocalReminderScheduler.resolveLocalLocation(
      now,
      platformTimeZoneId: 'Asia/Manila',
    );
    expect(manila.name, 'Asia/Manila');

    // Whole-hour offset fallback without platform ID resolves to Etc/GMT-8
    // (never Antarctica/Casey, whose offset changed in tzdata 2023c).
    final plusEight = LocalReminderScheduler.resolveLocalLocation(
      now,
      offsetOverride: const Duration(hours: 8),
      timeZoneNameOverride: 'PST',
    );
    expect(plusEight.name, 'Etc/GMT-8');
    expect(
      plusEight.timeZone(now.millisecondsSinceEpoch).offset,
      const Duration(hours: 8),
    );

    final minusFive = LocalReminderScheduler.resolveLocalLocation(
      now,
      offsetOverride: const Duration(hours: -5),
      timeZoneNameOverride: 'EST',
    );
    expect(minusFive.name, 'Etc/GMT+5');
    expect(
      minusFive.timeZone(now.millisecondsSinceEpoch).offset,
      const Duration(hours: -5),
    );

    // Fractional-hour offset avoids Antarctica/* zones as well.
    final india = LocalReminderScheduler.resolveLocalLocation(
      now,
      offsetOverride: const Duration(hours: 5, minutes: 30),
      timeZoneNameOverride: 'IST',
    );
    expect(india.name, isNot(startsWith('Antarctica/')));
    expect(
      india.timeZone(now.millisecondsSinceEpoch).offset,
      const Duration(hours: 5, minutes: 30),
    );
  });

  testWidgets(
    'LocalReminderScheduler degrades cleanly without native bindings',
    (tester) async {
      final now = DateTime(2026, 11, 22, 10, 0);
      final scheduler = LocalReminderScheduler(clock: () => now);
      final task = PlannerTask(
        id: 1,
        title: 'Lab 5',
        notes: '',
        dueAt: DateTime(2026, 11, 22, 12, 0),
        priority: TaskPriority.medium,
        isCompleted: false,
        createdAt: now,
        updatedAt: now,
        completedAt: null,
        reminderMinutesBefore: 15,
      );
      await scheduler.syncTaskReminder(task);
      final defaultTask = PlannerTask(
        id: 2,
        title: 'Default Lab',
        notes: '',
        dueAt: DateTime(2026, 11, 24, 12, 0),
        priority: TaskPriority.medium,
        isCompleted: false,
        createdAt: now,
        updatedAt: now,
        completedAt: null,
        reminderMinutesBefore: null,
      );
      await scheduler.syncTaskReminder(defaultTask, defaultMinutesBefore: 1440);
      await scheduler.cancelTaskReminder(1);
      await scheduler.cancelTaskReminder(2);
    },
  );
}
