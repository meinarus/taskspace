import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/domain/models/planner_task.dart';

void main() {
  test('Daily and weekly rules keep the deadline time when skipping dates', () {
    final due = DateTime(2026, 11, 25, 15, 30);
    expect(
      TaskRepeat.daily.nextDeadline(due, DateTime(2026, 11, 24)),
      DateTime(2026, 11, 26, 15, 30),
    );
    expect(
      TaskRepeat.daily.nextDeadline(due, DateTime(2026, 12, 1, 15)),
      DateTime(2026, 12, 1, 15, 30),
    );
    expect(
      TaskRepeat.weekly.nextDeadline(due, DateTime(2026, 12, 9, 15, 30)),
      DateTime(2026, 12, 16, 15, 30),
    );
  });

  test(
    'Monthly rules clamp at the end of leap February and skip expired dates',
    () {
      final due = DateTime(2028, 1, 31, 10);
      expect(
        TaskRepeat.monthly.nextDeadline(due, due),
        DateTime(2028, 2, 29, 10),
      );
      expect(
        TaskRepeat.monthly.nextDeadline(due, DateTime(2028, 4, 30, 10)),
        DateTime(2028, 5, 31, 10),
      );
    },
  );
}
