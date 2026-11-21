import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/data/repositories/brightspace_repository.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';
import 'package:taskspace/domain/models/brightspace_coursework.dart';

import '../../support/brightspace_fakes.dart';

void main() {
  late MemoryBrightspaceStorage storage;
  late FakeBrightspaceApi api;
  late BrightspaceRepository repository;
  setUp(() {
    storage = MemoryBrightspaceStorage();
    api = FakeBrightspaceApi();
    repository = BrightspaceRepository(api: api, storage: storage);
  });
  tearDown(() => api.close());

  Future<void> connect() =>
      repository.connect('https://school.example/d2l/home', testCredentials);

  test(
    'Keeps pin and semester metadata across restart and session expiry',
    () async {
      api.courses = [
        BrightspaceCourse(
          id: '101',
          name: 'Course',
          pinnedAt: DateTime.utc(2026, 11, 20),
          semesters: const [
            BrightspaceSemester(id: '7', name: 'SY: 2627-1st Semester'),
          ],
        ),
      ];
      api.semesterDetailsUnavailable = true;
      await connect();
      final restarted = BrightspaceRepository(api: api, storage: storage);
      final account = (await restarted.readAccount())!;
      expect(account.courses.single.isPinned, isTrue);
      expect(
        account.courses.single.semesters.single.name,
        'SY: 2627-1st Semester',
      );
      expect(account.semesterDetailsUnavailable, isTrue);
      api.failure = const BrightspaceException(BrightspaceFailure.expired);
      await expectLater(
        restarted.refreshCourses(),
        throwsA(isA<BrightspaceException>()),
      );
      expect(
        (await restarted.readAccount())!.courses.single.semesters.single.id,
        '7',
      );
    },
  );

  test(
    'Reads connections saved before pin and semester metadata was added',
    () async {
      await connect();
      final old = jsonDecode(storage.value!) as Map<String, dynamic>;
      old.remove('semesterDetailsUnavailable');
      for (final course in old['courses'] as List<dynamic>) {
        final data = course as Map<String, dynamic>;
        data.remove('pinnedAt');
        data.remove('semesters');
      }
      storage.value = jsonEncode(old);
      final account = (await repository.readAccount())!;
      expect(account.courses, hasLength(2));
      expect(
        account.courses.every(
          (course) => !course.isPinned && course.semesters.isEmpty,
        ),
        isTrue,
      );
      expect(account.semesterDetailsUnavailable, isFalse);
      expect(account.needsReconnect, isFalse);
    },
  );

  test('Persists course choices across repository restarts, including no selection', () async {
    await connect();
    expect((await repository.readAccount())!.selectedCourseIds, isEmpty);
    await repository.saveSelection({'101', '102'});
    final restarted = BrightspaceRepository(api: api, storage: storage);
    expect((await restarted.readAccount())!.selectedCourseIds, {'101', '102'});
    await restarted.saveSelection({});
    expect((await repository.readAccount())!.selectedCourseIds, isEmpty);
    expect((await repository.readAccount())!.origin, 'https://school.example');
  });

  test('Session expiry removes credentials but keeps courses and selection for reconnect', () async {
    await connect();
    await repository.saveSelection({'101'});
    api.failure = const BrightspaceException(BrightspaceFailure.expired);
    await expectLater(
      repository.refreshCourses(),
      throwsA(isA<BrightspaceException>()),
    );
    final expired = (await repository.readAccount())!;
    expect(expired.needsReconnect, isTrue);
    expect(expired.courses, hasLength(2));
    expect(expired.selectedCourseIds, {'101'});
    expect(storage.value, isNot(contains('test-session')));
    expect(storage.value, isNot(contains('test-secure-session')));
    // Choices can still be edited offline while disconnected.
    await repository.saveSelection({'102'});
    api.failure = null;
    await connect();
    final restored = (await repository.readAccount())!;
    expect(restored.needsReconnect, isFalse);
    expect(restored.selectedCourseIds, {'102'});
  });

  for (final kind in [
    BrightspaceFailure.network,
    BrightspaceFailure.denied,
    BrightspaceFailure.invalidResponse,
  ]) {
    test('$kind preserves the entire saved connection', () async {
      await connect();
      await repository.saveSelection({'101'});
      final original = storage.value;
      api.failure = BrightspaceException(kind);
      await expectLater(
        repository.refreshCourses(),
        throwsA(isA<BrightspaceException>()),
      );
      expect(storage.value, original);
      await expectLater(connect(), throwsA(isA<BrightspaceException>()));
      expect(storage.value, original);
    });
  }

  test('Changing account or school starts a fresh selection', () async {
    await connect();
    await repository.saveSelection({'101'});
    api.userId = '99';
    await connect();
    expect((await repository.readAccount())!.selectedCourseIds, isEmpty);
    await repository.saveSelection({'102'});
    await repository.connect('https://other.example', testCredentials);
    expect((await repository.readAccount())!.selectedCourseIds, isEmpty);
  });

  test(
    'An unexpected identity change during refresh requires reconnect',
    () async {
      await connect();
      await repository.saveSelection({'101'});
      api.userId = '99';
      await expectLater(
        repository.refreshCourses(),
        throwsA(isA<BrightspaceException>()),
      );
      final account = (await repository.readAccount())!;
      expect(account.userId, '42');
      expect(account.needsReconnect, isTrue);
      expect(account.selectedCourseIds, {'101'});
    },
  );

  test('Refresh keeps selections for temporarily unavailable courses until an explicit save', () async {
    await connect();
    await repository.saveSelection({'101', '102'});
    api.courses = [api.courses.first];
    await repository.refreshCourses();
    expect((await repository.readAccount())!.selectedCourseIds, {'101', '102'});
    await repository.saveSelection({'101'});
    expect((await repository.readAccount())!.selectedCourseIds, {'101'});
    await expectLater(
      repository.saveSelection({'999'}),
      throwsA(isA<BrightspaceException>()),
    );
  });

  test(
    'Failed storage write does not report a successful selection change',
    () async {
      await connect();
      final original = storage.value;
      storage.failWrites = true;
      await expectLater(
        repository.saveSelection({'101'}),
        throwsA(isA<BrightspaceException>()),
      );
      expect(storage.value, original);
    },
  );

  test(
    'Corrupt saved data reports an error and can be explicitly removed',
    () async {
      storage.value = '{broken';
      await expectLater(
        repository.readAccount(),
        throwsA(isA<BrightspaceException>()),
      );
      expect(storage.value, '{broken');
      await repository.disconnect();
      expect(await repository.readAccount(), isNull);
    },
  );

  test(
    'Fetches coursework only for selected courses and persists lastSyncedAt',
    () async {
      await connect();
      await repository.saveSelection({'101'});
      api.courseworkItems = [
        const BrightspaceCourseworkItem(
          courseId: '101',
          courseName: 'Software Engineering 2',
          itemId: '1',
          kind: BrightspaceItemKind.assignment,
          title: 'Milestone 4',
        ),
        const BrightspaceCourseworkItem(
          courseId: '102',
          courseName: 'Algorithms',
          itemId: '2',
          kind: BrightspaceItemKind.quiz,
          title: 'Ignored Quiz',
        ),
      ];

      final fetched = await repository.fetchSelectedCoursework();
      expect(fetched.items.map((item) => item.title), ['Milestone 4']);

      final syncedAt = DateTime(2026, 11, 21, 18, 30);
      await repository.recordSync(syncedAt);
      final restarted = BrightspaceRepository(api: api, storage: storage);
      expect((await restarted.readAccount())!.lastSyncedAt, syncedAt);
    },
  );

  test('Session expiry during coursework sync requires reconnect and keeps selection', () async {
    await connect();
    await repository.saveSelection({'101'});
    api.failure = const BrightspaceException(BrightspaceFailure.expired);
    await expectLater(
      repository.fetchSelectedCoursework(),
      throwsA(isA<BrightspaceException>()),
    );
    final account = (await repository.readAccount())!;
    expect(account.needsReconnect, isTrue);
    expect(account.selectedCourseIds, {'101'});
  });

  test(
    'Persists autoSyncEnabled setting and defaults older data to true',
    () async {
      await connect();
      expect((await repository.readAccount())!.autoSyncEnabled, isTrue);

      await repository.setAutoSyncEnabled(false);
      final restarted = BrightspaceRepository(api: api, storage: storage);
      expect((await restarted.readAccount())!.autoSyncEnabled, isFalse);

      final raw = jsonDecode(storage.value!) as Map<String, dynamic>;
      raw.remove('autoSyncEnabled');
      storage.value = jsonEncode(raw);
      expect((await restarted.readAccount())!.autoSyncEnabled, isTrue);
    },
  );
}
