class BrightspaceSemester {
  const BrightspaceSemester({required this.id, required this.name});

  final String id;
  final String name;
}

class BrightspaceCourse {
  const BrightspaceCourse({
    required this.id,
    required this.name,
    this.code = '',
    this.pinnedAt,
    this.semesters = const [],
  });

  final String id;
  final String name;
  final String code;
  final DateTime? pinnedAt;
  final List<BrightspaceSemester> semesters;

  bool get isPinned => pinnedAt != null;

  BrightspaceCourse withSemesters(List<BrightspaceSemester> semesters) =>
      BrightspaceCourse(
        id: id,
        name: name,
        code: code,
        pinnedAt: pinnedAt,
        semesters: List.unmodifiable(semesters),
      );
}

class BrightspaceAccount {
  BrightspaceAccount({
    required this.origin,
    required this.userId,
    required this.displayName,
    required List<BrightspaceCourse> courses,
    required Set<String> selectedCourseIds,
    this.needsReconnect = false,
    this.semesterDetailsUnavailable = false,
    this.lastSyncedAt,
    this.autoSyncEnabled = true,
  }) : courses = List.unmodifiable(courses),
       selectedCourseIds = Set.unmodifiable(selectedCourseIds);

  final String origin;
  final String userId;
  final String displayName;
  final List<BrightspaceCourse> courses;
  final Set<String> selectedCourseIds;
  final bool needsReconnect;
  final bool semesterDetailsUnavailable;
  final DateTime? lastSyncedAt;
  final bool autoSyncEnabled;

  List<BrightspaceCourse> get selectedCourses => [
    for (final course in courses)
      if (selectedCourseIds.contains(course.id)) course,
  ];

  BrightspaceAccount copyWith({
    Set<String>? selectedCourseIds,
    bool? needsReconnect,
    DateTime? lastSyncedAt,
    bool? autoSyncEnabled,
  }) => BrightspaceAccount(
    origin: origin,
    userId: userId,
    displayName: displayName,
    courses: courses,
    selectedCourseIds: selectedCourseIds ?? this.selectedCourseIds,
    needsReconnect: needsReconnect ?? this.needsReconnect,
    semesterDetailsUnavailable: semesterDetailsUnavailable,
    lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    autoSyncEnabled: autoSyncEnabled ?? this.autoSyncEnabled,
  );
}

enum BrightspaceFailure { expired, denied, network, invalidResponse, storage }

class BrightspaceException implements Exception {
  const BrightspaceException(this.kind);

  final BrightspaceFailure kind;

  String get message => switch (kind) {
    BrightspaceFailure.expired =>
      'Your Brightspace session expired. Reconnect to load your courses.',
    BrightspaceFailure.denied => 'Brightspace did not allow access to your courses. Check your school’s access settings.',
    BrightspaceFailure.network =>
      'Could not reach Brightspace. Check your connection and try again.',
    BrightspaceFailure.invalidResponse => 'Could not read the Brightspace response. Check the school address and try again.',
    BrightspaceFailure.storage =>
      'Could not access the saved connection. Try again.',
  };

  @override
  String toString() => message;
}

Uri brightspaceOrigin(String input) {
  final text = input.trim();
  final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      !uri.host.contains('.') ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.hasPort && uri.port != 443)) {
    throw const FormatException(
      'Enter your school’s HTTPS Brightspace address.',
    );
  }
  // Accept a copied course/login URL, but send API calls only to its origin.
  return Uri(scheme: 'https', host: uri.host.toLowerCase());
}
