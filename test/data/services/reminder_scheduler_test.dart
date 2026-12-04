import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/data/services/reminder_scheduler.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/reminder.dart';

import '../../support/fake_reminder_scheduler.dart';

void main() {
  test('Task and class notification IDs never collide', () {
    final ids = <int>{};
    for (var i = 1; i <= 100; i++) {
      expect(ids.add(taskNotificationId(i)), isTrue);
      expect(ids.add(scheduleNotificationId(i)), isTrue);
    }
  });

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
    expect(
      computeTaskReminderTime(inheritedTask, now, defaultMinutesBefore: null),
      isNull,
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

    // 2. Switching defaults to Manual only (null) cancels inherited (1, 10)
    // while preserving custom overrides (2, 11).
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
    expect(scheduler.activeTaskOffsets, {2: 60});
    expect(scheduler.activeScheduleOffsets, {11: 30});
    expect(scheduler.cancelledTaskIds, containsAll([1, 3]));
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
    expect(scheduler.activeScheduleOffsets, isEmpty);
    expect(scheduler.cancelledTaskIds, containsAll([1, 2, 3]));
    expect(scheduler.cancelledScheduleIds, containsAll([10, 11]));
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
