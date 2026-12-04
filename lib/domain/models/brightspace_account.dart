import 'brightspace_coursework.dart';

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

enum BrightspaceImportFolderMode { byKind, inbox }

enum BrightspaceFolderTargetKind { autoDefault, folder, inbox }

class BrightspaceFolderDestination {
  const BrightspaceFolderDestination.autoDefault(String name)
    : target = BrightspaceFolderTargetKind.autoDefault,
      folderId = null,
      folderName = name;

  const BrightspaceFolderDestination.folder({
    required int id,
    required String name,
  }) : target = BrightspaceFolderTargetKind.folder,
       folderId = id,
       folderName = name;

  const BrightspaceFolderDestination.inbox()
    : target = BrightspaceFolderTargetKind.inbox,
      folderId = null,
      folderName = null;

  final BrightspaceFolderTargetKind target;
  final int? folderId;
  final String? folderName;

  Map<String, Object?> toJson() => {
    'target': target.name,
    if (folderId != null) 'folderId': folderId,
    if (folderName != null) 'folderName': folderName,
  };

  factory BrightspaceFolderDestination.fromJson(
    Object? raw, {
    required String fallbackDefaultName,
  }) {
    if (raw is! Map<String, dynamic>) {
      return BrightspaceFolderDestination.autoDefault(fallbackDefaultName);
    }
    final targetName = raw['target'] as String?;
    switch (targetName) {
      case 'inbox':
        return const BrightspaceFolderDestination.inbox();
      case 'folder':
        final id = raw['folderId'];
        final name = raw['folderName'];
        if (id is int && id > 0 && name is String && name.trim().isNotEmpty) {
          return BrightspaceFolderDestination.folder(id: id, name: name.trim());
        }
        return const BrightspaceFolderDestination.inbox();
      case 'autoDefault':
        final name = raw['folderName'];
        if (name is String && name.trim().isNotEmpty) {
          return BrightspaceFolderDestination.autoDefault(name.trim());
        }
        return BrightspaceFolderDestination.autoDefault(fallbackDefaultName);
      default:
        return BrightspaceFolderDestination.autoDefault(fallbackDefaultName);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is BrightspaceFolderDestination &&
      other.target == target &&
      other.folderId == folderId &&
      other.folderName == folderName;

  @override
  int get hashCode => Object.hash(target, folderId, folderName);
}

class BrightspaceImportFolders {
  const BrightspaceImportFolders({
    this.mode = BrightspaceImportFolderMode.byKind,
    this.assignments = const BrightspaceFolderDestination.autoDefault(
      defaultAssignmentFolderName,
    ),
    this.quizzes = const BrightspaceFolderDestination.autoDefault(
      defaultQuizFolderName,
    ),
    this.replaceEpoch = 0,
  });

  const BrightspaceImportFolders.inboxOnly({this.replaceEpoch = 0})
    : mode = BrightspaceImportFolderMode.inbox,
      assignments = const BrightspaceFolderDestination.autoDefault(
        defaultAssignmentFolderName,
      ),
      quizzes = const BrightspaceFolderDestination.autoDefault(
        defaultQuizFolderName,
      );

  static const defaultAssignmentFolderName = 'Assignments';
  static const defaultQuizFolderName = 'Quizzes';

  final BrightspaceImportFolderMode mode;
  final BrightspaceFolderDestination assignments;
  final BrightspaceFolderDestination quizzes;
  final int replaceEpoch;

  BrightspaceFolderDestination destinationFor(BrightspaceItemKind kind) =>
      kind == BrightspaceItemKind.quiz ? quizzes : assignments;

  BrightspaceImportFolders withDestination(
    BrightspaceItemKind kind,
    BrightspaceFolderDestination destination,
  ) => kind == BrightspaceItemKind.quiz
      ? copyWith(quizzes: destination)
      : copyWith(assignments: destination);

  BrightspaceImportFolders copyWith({
    BrightspaceImportFolderMode? mode,
    BrightspaceFolderDestination? assignments,
    BrightspaceFolderDestination? quizzes,
    int? replaceEpoch,
  }) => BrightspaceImportFolders(
    mode: mode ?? this.mode,
    assignments: assignments ?? this.assignments,
    quizzes: quizzes ?? this.quizzes,
    replaceEpoch: replaceEpoch ?? this.replaceEpoch,
  );

  /// Invalidates any numeric folder ID bindings stamped with a different
  /// database replace epoch so stale IDs can never collide with reused IDs
  /// after a Replace backup restore (even if a prior secure-storage write failed).
  BrightspaceImportFolders reconcileWithEpoch(int currentReplaceEpoch) {
    if (replaceEpoch == currentReplaceEpoch) return this;
    BrightspaceFolderDestination invalidate(BrightspaceFolderDestination dest) {
      if (dest.target == BrightspaceFolderTargetKind.folder) {
        return const BrightspaceFolderDestination.inbox();
      }
      return dest;
    }

    return copyWith(
      assignments: invalidate(assignments),
      quizzes: invalidate(quizzes),
      replaceEpoch: currentReplaceEpoch,
    );
  }

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'assignments': assignments.toJson(),
    'quizzes': quizzes.toJson(),
    'replaceEpoch': replaceEpoch,
  };

  factory BrightspaceImportFolders.fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      return const BrightspaceImportFolders();
    }
    final mode = raw['mode'] == BrightspaceImportFolderMode.inbox.name
        ? BrightspaceImportFolderMode.inbox
        : BrightspaceImportFolderMode.byKind;
    final rawEpoch = raw['replaceEpoch'];
    final replaceEpoch = rawEpoch is int && rawEpoch >= 0 ? rawEpoch : 0;
    return BrightspaceImportFolders(
      mode: mode,
      assignments: BrightspaceFolderDestination.fromJson(
        raw['assignments'],
        fallbackDefaultName: defaultAssignmentFolderName,
      ),
      quizzes: BrightspaceFolderDestination.fromJson(
        raw['quizzes'],
        fallbackDefaultName: defaultQuizFolderName,
      ),
      replaceEpoch: replaceEpoch,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BrightspaceImportFolders &&
      other.mode == mode &&
      other.assignments == assignments &&
      other.quizzes == quizzes &&
      other.replaceEpoch == replaceEpoch;

  @override
  int get hashCode => Object.hash(mode, assignments, quizzes, replaceEpoch);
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
    this.importFolders = const BrightspaceImportFolders(),
    this.connectionToken = '',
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
  final BrightspaceImportFolders importFolders;
  final String connectionToken;

  List<BrightspaceCourse> get selectedCourses => [
    for (final course in courses)
      if (selectedCourseIds.contains(course.id)) course,
  ];

  BrightspaceAccount copyWith({
    Set<String>? selectedCourseIds,
    bool? needsReconnect,
    DateTime? lastSyncedAt,
    bool? autoSyncEnabled,
    BrightspaceImportFolders? importFolders,
    String? connectionToken,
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
    importFolders: importFolders ?? this.importFolders,
    connectionToken: connectionToken ?? this.connectionToken,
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
