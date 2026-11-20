import 'package:flutter/services.dart';

import '../../domain/models/brightspace_account.dart';
import 'brightspace_api.dart';

abstract interface class BrightspaceBrowserSession {
  Future<BrightspaceCredentials> readCredentials(String origin);
  Future<void> clear();
}

class AndroidBrightspaceBrowserSession implements BrightspaceBrowserSession {
  static const _channel = MethodChannel('taskspace/brightspace_session');

  @override
  Future<BrightspaceCredentials> readCredentials(String origin) async {
    final cookies = await _channel.invokeMapMethod<String, String>(
      'readCookies',
      {'origin': brightspaceOrigin(origin).origin},
    );
    return BrightspaceCredentials(cookies ?? {});
  }

  @override
  Future<void> clear() => _channel.invokeMethod<void>('clear');
}
