enum BrightspaceItemKind {
  assignment('Assignment'),
  quiz('Quiz');

  const BrightspaceItemKind(this.label);

  final String label;
}

class BrightspaceCourseworkItem {
  const BrightspaceCourseworkItem({
    required this.courseId,
    required this.courseName,
    required this.itemId,
    required this.kind,
    required this.title,
    this.notes = '',
    this.dueAt,
    this.completedAt,
  });

  final String courseId;
  final String courseName;
  final String itemId;
  final BrightspaceItemKind kind;
  final String title;
  final String notes;
  final DateTime? dueAt;
  final DateTime? completedAt;
}

class BrightspaceCourseworkResult {
  BrightspaceCourseworkResult({
    required this.origin,
    required List<BrightspaceCourseworkItem> items,
    Set<String> partialCourseIds = const {},
    Set<String> completionUnavailableCourseIds = const {},
  }) : items = List.unmodifiable(items),
       partialCourseIds = Set.unmodifiable(partialCourseIds),
       completionUnavailableCourseIds = Set.unmodifiable(
         completionUnavailableCourseIds,
       );

  final String origin;
  final List<BrightspaceCourseworkItem> items;
  final Set<String> partialCourseIds;
  final Set<String> completionUnavailableCourseIds;
}

class BrightspaceSyncSummary {
  const BrightspaceSyncSummary({
    required this.importedCount,
    required this.updatedCount,
    required this.unchangedCount,
    required this.courseCount,
    required this.partialCourseCount,
    required this.syncedAt,
    this.completionUnavailableCourseCount = 0,
  });

  final int importedCount;
  final int updatedCount;
  final int unchangedCount;
  final int courseCount;
  final int partialCourseCount;
  final DateTime syncedAt;
  final int completionUnavailableCourseCount;
}
