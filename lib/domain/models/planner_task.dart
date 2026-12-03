import 'brightspace_coursework.dart';

enum TaskPriority {
  low('Low'),
  medium('Medium'),
  high('High');

  const TaskPriority(this.label);

  final String label;
}

enum TaskRepeat {
  daily('Daily'),
  weekly('Weekly'),
  monthly('Monthly');

  const TaskRepeat(this.label);

  final String label;

  DateTime nextDeadline(
    DateTime dueAt,
    DateTime completedAt, {
    int? monthlyDay,
  }) {
    final due = dueAt.toLocal();
    final completed = completedAt.toLocal();
    DateTime deadline(int month, int day) => DateTime(
      due.year,
      month,
      day,
      due.hour,
      due.minute,
      due.second,
      due.millisecond,
      due.microsecond,
    );

    if (this == monthly) {
      final day = monthlyDay ?? due.day;
      final elapsedMonths =
          (completed.year - due.year) * 12 + completed.month - due.month;
      final month = due.month + (elapsedMonths < 1 ? 1 : elapsedMonths);
      DateTime inMonth(int value) {
        final lastDay = DateTime(due.year, value + 1, 0).day;
        return deadline(value, day > lastDay ? lastDay : day);
      }

      final candidate = inMonth(month);
      return candidate.isAfter(completed) ? candidate : inMonth(month + 1);
    }

    final interval = this == daily ? 1 : 7;
    // Date-only UTC arithmetic counts calendar days even across DST changes.
    final elapsedDays = DateTime.utc(
      completed.year,
      completed.month,
      completed.day,
    ).difference(DateTime.utc(due.year, due.month, due.day)).inDays;
    final intervals = elapsedDays ~/ interval;
    final day = due.day + (intervals < 1 ? 1 : intervals) * interval;
    final candidate = deadline(due.month, day);
    return candidate.isAfter(completed)
        ? candidate
        : deadline(due.month, day + interval);
  }
}

class TaskDraft {
  const TaskDraft({
    required this.title,
    this.notes = '',
    this.dueAt,
    this.doAt,
    this.priority = TaskPriority.medium,
    this.subjectId,
    this.folderId,
    this.labelIds = const [],
    this.reminderMinutesBefore,
    this.repeat,
  });

  final String title;
  final String notes;
  final DateTime? dueAt;
  final DateTime? doAt;
  final TaskPriority priority;
  final int? subjectId;
  final int? folderId;
  final List<int> labelIds;
  final int? reminderMinutesBefore;
  final TaskRepeat? repeat;

  int? repeatDayFor({DateTime? previousDueAt, int? previousRepeatDay}) {
    final due = dueAt?.toLocal();
    if (repeat != TaskRepeat.monthly || due == null) return null;
    final previous = previousDueAt?.toLocal();
    if (previous?.year == due.year &&
        previous?.month == due.month &&
        previous?.day == due.day) {
      return previousRepeatDay ?? due.day;
    }
    return due.day;
  }

  static String? validateTitle(String? title) {
    if (title == null || title.trim().isEmpty) return 'Enter a task title.';
    return null;
  }
}

class PlannerTask {
  const PlannerTask({
    required this.id,
    required this.title,
    required this.notes,
    required this.dueAt,
    this.doAt,
    required this.priority,
    required this.isCompleted,
    required this.createdAt,
    required this.updatedAt,
    required this.completedAt,
    this.subjectId,
    this.folderId,
    this.labelIds = const [],
    this.reminderMinutesBefore,
    this.repeat,
    this.repeatDay,
    this.brightspaceOrigin,
    this.brightspaceCourseId,
    this.brightspaceItemKind,
    this.brightspaceItemId,
    this.brightspaceSyncedAt,
  });

  final int id;
  final String title;
  final String notes;
  final DateTime? dueAt;
  final DateTime? doAt;
  final TaskPriority priority;
  final bool isCompleted;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;
  final int? subjectId;
  final int? folderId;
  final List<int> labelIds;
  final int? reminderMinutesBefore;
  final TaskRepeat? repeat;
  final int? repeatDay;
  final String? brightspaceOrigin;
  final String? brightspaceCourseId;
  final BrightspaceItemKind? brightspaceItemKind;
  final String? brightspaceItemId;
  final DateTime? brightspaceSyncedAt;

  bool get isBrightspaceImported =>
      brightspaceOrigin != null &&
      brightspaceCourseId != null &&
      brightspaceItemKind != null &&
      brightspaceItemId != null;
}
