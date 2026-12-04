import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:taskspace/data/services/taskspace_mutex.dart';

void main() {
  test('InMemoryTaskspaceMutex serializes contenders and supports zone re-entrancy', () async {
    final mutex = InMemoryTaskspaceMutex();
    final events = <String>[];
    final gate = Completer<void>();

    final first = mutex.synchronized(() async {
      events.add('first-start');
      await mutex.synchronized(() async {
        events.add('first-nested');
      });
      await gate.future;
      events.add('first-end');
    });

    final second = mutex.synchronized(() async {
      events.add('second-start');
    });

    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(events, ['first-start', 'first-nested']);

    gate.complete();
    await Future.wait([first, second]);
    expect(events, [
      'first-start',
      'first-nested',
      'first-end',
      'second-start',
    ]);
  });

  test('OsFileTaskspaceMutex strictly excludes a contender while a paused holder holds the OS lock past retry intervals', () async {
    final tempDir = await Directory.systemTemp.createTemp('taskspace_mutex_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final lockFile = File(p.join(tempDir.path, 'brightspace_sync.lock'));
    final mutexA = OsFileTaskspaceMutex(
      lockFileProvider: () async => lockFile,
      pollInterval: const Duration(milliseconds: 10),
    );
    final mutexB = OsFileTaskspaceMutex(
      lockFileProvider: () async => lockFile,
      pollInterval: const Duration(milliseconds: 10),
    );

    final events = <String>[];
    final holderEntered = Completer<void>();
    final releaseHolder = Completer<void>();

    final holder = mutexA.synchronized(() async {
      events.add('holder-enter');
      await mutexA.synchronized(() async {
        events.add('holder-nested');
      });
      holderEntered.complete();
      await releaseHolder.future;
      events.add('holder-exit');
    });

    await holderEntered.future;

    final contender = mutexB.synchronized(() async {
      events.add('contender-enter');
    });

    // Hold the lock well past several poll intervals to prove zero lock stealing.
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(events, ['holder-enter', 'holder-nested']);

    releaseHolder.complete();
    await Future.wait([holder, contender]);
    expect(events, [
      'holder-enter',
      'holder-nested',
      'holder-exit',
      'contender-enter',
    ]);
  });

  testWidgets('sharedBrightspaceMutex works inside testWidgets FakeAsync', (
    tester,
  ) async {
    expect(Platform.environment.containsKey('FLUTTER_TEST'), isTrue);
    var ran = false;
    await sharedBrightspaceMutex.synchronized(() async {
      await sharedBrightspaceMutex.synchronized(() async {
        ran = true;
      });
    });
    expect(ran, isTrue);
  });
}
