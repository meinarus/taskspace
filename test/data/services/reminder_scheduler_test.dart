import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/data/services/reminder_scheduler.dart';
import 'package:taskspace/domain/models/class_schedule.dart';
import 'package:taskspace/domain/models/planner_task.dart';
import 'package:taskspace/domain/models/reminder.dart';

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

  test('formatReminderOffset formats presets clearly', () {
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
      await scheduler.cancelTaskReminder(1);
    },
  );
}
