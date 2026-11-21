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
  });

  final String courseId;
  final String courseName;
  final String itemId;
  final BrightspaceItemKind kind;
  final String title;
  final String notes;
  final DateTime? dueAt;
}

class BrightspaceCourseworkResult {
  BrightspaceCourseworkResult({
    required this.origin,
    required List<BrightspaceCourseworkItem> items,
    Set<String> partialCourseIds = const {},
  }) : items = List.unmodifiable(items),
       partialCourseIds = Set.unmodifiable(partialCourseIds);

  final String origin;
  final List<BrightspaceCourseworkItem> items;
  final Set<String> partialCourseIds;
}

class BrightspaceSyncSummary {
  const BrightspaceSyncSummary({
    required this.importedCount,
    required this.updatedCount,
    required this.unchangedCount,
    required this.courseCount,
    required this.partialCourseCount,
    required this.syncedAt,
  });

  final int importedCount;
  final int updatedCount;
  final int unchangedCount;
  final int courseCount;
  final int partialCourseCount;
  final DateTime syncedAt;
}
