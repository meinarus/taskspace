import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskspace/data/services/brightspace_browser_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('taskspace/brightspace_session');
  final calls = <MethodCall>[];
  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'readCookies') {
            return {
              'd2lSessionVal': 'session',
              'd2lSecureSessionVal': 'secure',
              'unrelated': 'excluded',
            };
          }
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  test(
    'Reads only Brightspace credentials for the normalized school origin',
    () async {
      final browser = AndroidBrightspaceBrowserSession();
      final credentials = await browser.readCredentials(
        'school.example/d2l/home/101',
      );
      expect(credentials.cookies, {
        'd2lSessionVal': 'session',
        'd2lSecureSessionVal': 'secure',
      });
      expect(calls.single.method, 'readCookies');
      expect(calls.single.arguments, {'origin': 'https://school.example'});
      await browser.clear();
      expect(calls.last.method, 'clear');
    },
  );

  test(
    'An unsafe school origin never reaches the native cookie store',
    () async {
      await expectLater(
        AndroidBrightspaceBrowserSession().readCredentials(
          'http://school.example',
        ),
        throwsFormatException,
      );
      expect(calls, isEmpty);
    },
  );
}
