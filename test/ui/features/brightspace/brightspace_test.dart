import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskspace/app/app.dart';
import 'package:taskspace/app/providers.dart';
import 'package:taskspace/data/repositories/brightspace_repository.dart';
import 'package:taskspace/domain/models/brightspace_account.dart';

import '../../../support/brightspace_fakes.dart';
import '../../../support/memory_organization_repository.dart';
import '../../../support/memory_task_repository.dart';

void main() {
  late MemoryBrightspaceStorage storage;
  late FakeBrightspaceApi api;
  late BrightspaceRepository repository;
  late FakeBrightspaceBrowserSession browser;
  late MemoryTaskRepository tasks;
  late MemoryOrganizationRepository organization;

  setUp(() {
    storage = MemoryBrightspaceStorage();
    api = FakeBrightspaceApi();
    repository = BrightspaceRepository(api: api, storage: storage);
    browser = FakeBrightspaceBrowserSession();
    tasks = MemoryTaskRepository();
    organization = MemoryOrganizationRepository();
  });
  tearDown(() async {
    api.close();
    await tasks.close();
    await organization.close();
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.pumpAndSettle();
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find
            .byWidgetPredicate(
              (widget) => widget is Scrollable && widget.axis == Axis.vertical,
            )
            .last,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> launch(WidgetTester tester, {bool largeText = false}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          organizationRepositoryProvider.overrideWithValue(organization),
          brightspaceRepositoryProvider.overrideWithValue(repository),
          brightspaceBrowserSessionProvider.overrideWithValue(browser),
        ],
        child: largeText
            ? const MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(2)),
                child: TaskspaceApp(),
              )
            : const TaskspaceApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Brightspace'));
  }

  Future<void> connect() async {
    await repository.connect('https://school.example', testCredentials);
  }

  testWidgets('Validates the school address before opening sign-in', (
    tester,
  ) async {
    await launch(tester);
    await tap(tester, find.text('Connect Brightspace'));
    expect(
      find.text('Enter your school’s HTTPS Brightspace address.'),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const Key('brightspace-address')),
      'http://school.example',
    );
    await tap(tester, find.text('Connect Brightspace'));
    expect(
      find.text('Enter your school’s HTTPS Brightspace address.'),
      findsOneWidget,
    );
    expect(storage.value, isNull);
  });

  testWidgets(
    'Selects, searches, saves, and reselects courses, including clearing all',
    (tester) async {
      await connect();
      await launch(tester);
      await tap(tester, find.text('Manage courses'));
      await tap(tester, find.byKey(const ValueKey('course-101')));
      await tester.enterText(find.byKey(const Key('course-search')), 'CS2');
      await tester.pumpAndSettle();
      expect(find.text('Software Engineering 2'), findsNothing);
      await tap(tester, find.byKey(const ValueKey('course-102')));
      await tap(tester, find.text('Save courses'));
      expect(find.text('2 courses selected'), findsOneWidget);
      expect((await repository.readAccount())!.selectedCourseIds, {
        '101',
        '102',
      });
      await tap(tester, find.text('Manage courses'));
      await tap(tester, find.byKey(const ValueKey('course-101')));
      await tap(tester, find.byKey(const ValueKey('course-102')));
      await tap(tester, find.text('Save courses'));
      expect(find.text('0 courses selected'), findsOneWidget);
      expect((await repository.readAccount())!.selectedCourseIds, isEmpty);
    },
  );

  testWidgets('Back navigation confirms unsaved changes and can discard them', (
    tester,
  ) async {
    await connect();
    await launch(tester);
    await tap(tester, find.text('Manage courses'));
    await tap(tester, find.byKey(const ValueKey('course-101')));
    await tap(tester, find.byTooltip('Back'));
    expect(find.text('Discard course changes?'), findsOneWidget);
    await tap(tester, find.text('Keep editing'));
    expect(find.text('1 selected'), findsOneWidget);
    await tap(tester, find.byTooltip('Back'));
    await tap(tester, find.text('Discard'));
    expect(find.text('0 courses selected'), findsOneWidget);
    expect((await repository.readAccount())!.selectedCourseIds, isEmpty);
  });

  testWidgets(
    'Session expiry offers reconnect while preserving course selection',
    (tester) async {
      await connect();
      await repository.saveSelection({'101'});
      api.failure = const BrightspaceException(BrightspaceFailure.expired);
      await launch(tester);
      await tap(tester, find.text('Refresh courses'));
      expect(find.text('Reconnect Brightspace'), findsOneWidget);
      expect(find.text('1 course selected'), findsOneWidget);
      await tap(tester, find.text('Manage courses'));
      expect(
        find.text(
          'Showing saved courses. Reconnect Brightspace to update this list.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(const ValueKey('course-101')))
            .value,
        isTrue,
      );
    },
  );

  testWidgets('A failed save keeps the draft selection for retry', (
    tester,
  ) async {
    await connect();
    await launch(tester);
    await tap(tester, find.text('Manage courses'));
    await tap(tester, find.byKey(const ValueKey('course-101')));
    storage.failWrites = true;
    await tap(tester, find.text('Save courses'));
    expect(
      find.text('Could not access the saved connection. Try again.'),
      findsOneWidget,
    );
    expect(find.text('1 selected'), findsOneWidget);
    expect((await repository.readAccount())!.selectedCourseIds, isEmpty);
    storage.failWrites = false;
    await tap(tester, find.text('Save courses'));
    expect(find.text('1 course selected'), findsOneWidget);
  });

  testWidgets(
    'Disconnect requires confirmation and clears both saved and browser sessions',
    (tester) async {
      await connect();
      await repository.saveSelection({'101'});
      await launch(tester);
      await tap(tester, find.text('Disconnect Brightspace'));
      await tap(tester, find.text('Cancel'));
      expect(await repository.readAccount(), isNotNull);
      await tap(tester, find.text('Disconnect Brightspace'));
      await tap(tester, find.text('Disconnect'));
      expect(await repository.readAccount(), isNull);
      expect(browser.clearCount, 1);
      expect(find.text('Connect Brightspace'), findsOneWidget);
    },
  );

  testWidgets(
    'Long course names and large text remain usable on a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      api.courses = [
        const BrightspaceCourse(
          id: '101',
          name: 'Software Engineering 2 with a long course name and section information',
        ),
      ];
      await connect();
      await launch(tester, largeText: true);
      await tap(tester, find.text('Manage courses'));
      await tap(tester, find.byKey(const ValueKey('course-101')));
      await tap(tester, find.text('Save courses'));
      expect((await repository.readAccount())!.selectedCourseIds, {'101'});
      expect(tester.takeException(), isNull);
    },
  );
}
