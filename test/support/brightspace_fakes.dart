import 'package:taskspace/data/services/brightspace_api.dart';
import 'package:taskspace/data/services/brightspace_browser_session.dart';
import 'package:taskspace/data/services/brightspace_storage.dart';
import 'package:taskspace/data/services/brightspace_sync_scheduler.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';

final testCredentials = BrightspaceCredentials({
  'd2lSessionVal': 'test-session',
  'd2lSecureSessionVal': 'test-secure-session',
});

class MemoryBrightspaceStorage implements BrightspaceStorage {
  String? value;
  bool failWrites = false;

  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async {
    if (failWrites) throw StateError('Storage unavailable');
    this.value = value;
  }

  @override
  Future<void> delete() async {
    if (failWrites) throw StateError('Storage unavailable');
    value = null;
  }
}

class FakeBrightspaceApi extends BrightspaceApi {
  bool semesterDetailsUnavailable = false;
  BrightspaceException? failure;
  String userId = '42';
  List<BrightspaceCourse> courses = [
    const BrightspaceCourse(
      id: '101',
      name: 'Software Engineering 2',
      code: 'SE2',
    ),
    const BrightspaceCourse(id: '102', name: 'Algorithms', code: 'CS2'),
  ];
  List<BrightspaceCourseworkItem> courseworkItems = [];
  Set<String> partialCourseIds = {};
  Set<String> completionUnavailableCourseIds = {};

  @override
  Future<BrightspaceApiResult> load(
    String origin,
    BrightspaceCredentials credentials,
  ) async {
    if (failure != null) throw failure!;
    if (!credentials.isComplete) {
      throw const BrightspaceException(BrightspaceFailure.expired);
    }
    return BrightspaceApiResult(
      userId: userId,
      displayName: 'Test Student',
      lpVersion: '1.49',
      leVersion: '1.82',
      courses: courses,
      semesterDetailsUnavailable: semesterDetailsUnavailable,
    );
  }

  @override
  Future<BrightspaceCourseworkResult> loadCoursework(
    String origin,
    String leVersion,
    BrightspaceCredentials credentials,
    List<BrightspaceCourse> courses, {
    required String userId,
  }) async {
    if (failure != null) throw failure!;
    if (!credentials.isComplete) {
      throw const BrightspaceException(BrightspaceFailure.expired);
    }
    final requestedIds = courses.map((course) => course.id).toSet();
    return BrightspaceCourseworkResult(
      origin: brightspaceOrigin(origin).origin,
      items: courseworkItems
          .where((item) => requestedIds.contains(item.courseId))
          .toList(),
      partialCourseIds: partialCourseIds.intersection(requestedIds),
      completionUnavailableCourseIds: completionUnavailableCourseIds
          .intersection(requestedIds),
    );
  }
}

class FakeBrightspaceBrowserSession implements BrightspaceBrowserSession {
  int clearCount = 0;
  @override
  Future<BrightspaceCredentials> readCredentials(String origin) async =>
      testCredentials;
  @override
  Future<void> clear() async {
    clearCount++;
  }
}

class FakeBrightspaceSyncScheduler implements BrightspaceSyncScheduler {
  final List<({bool enabled, bool hasCourses})> configureCalls = [];
  int cancelCount = 0;

  @override
  Future<void> configure({
    required bool enabled,
    required bool hasCourses,
  }) async {
    configureCalls.add((enabled: enabled, hasCourses: hasCourses));
  }

  @override
  Future<void> cancel() async {
    cancelCount++;
  }
}
