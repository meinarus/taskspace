import 'brightspace_coursework.dart';

enum TaskPriority {
  low('Low'),
  medium('Medium'),
  high('High');

  const TaskPriority(this.label);

  final String label;
}

class TaskDraft {
  const TaskDraft({
    required this.title,
    this.notes = '',
    this.dueAt,
    this.priority = TaskPriority.medium,
    this.subjectId,
    this.folderId,
    this.labelIds = const [],
    this.reminderMinutesBefore,
  });

  final String title;
  final String notes;
  final DateTime? dueAt;
  final TaskPriority priority;
  final int? subjectId;
  final int? folderId;
  final List<int> labelIds;
  final int? reminderMinutesBefore;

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
    required this.priority,
    required this.isCompleted,
    required this.createdAt,
    required this.updatedAt,
    required this.completedAt,
    this.subjectId,
    this.folderId,
    this.labelIds = const [],
    this.reminderMinutesBefore,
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
  final TaskPriority priority;
  final bool isCompleted;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;
  final int? subjectId;
  final int? folderId;
  final List<int> labelIds;
  final int? reminderMinutesBefore;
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
