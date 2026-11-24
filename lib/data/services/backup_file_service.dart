import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class BackupFileException implements Exception {
  const BackupFileException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class BackupFileService {
  Future<bool> saveBackupFile({
    required String suggestedName,
    required String content,
  });

  Future<String?> pickBackupFile();
}

class AndroidBackupFileService implements BackupFileService {
  static const _channel = MethodChannel('taskspace/backup');

  static bool get _isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<bool> saveBackupFile({
    required String suggestedName,
    required String content,
  }) async {
    if (!_isSupported) {
      throw const BackupFileException(
        'Backup file export is only supported on Android.',
      );
    }
    try {
      final saved = await _channel.invokeMethod<bool>('exportJson', {
        'fileName': suggestedName,
        'content': content,
      });
      return saved == true;
    } on PlatformException catch (error) {
      throw BackupFileException(
        error.message ?? 'Could not save the backup file.',
      );
    } on MissingPluginException {
      throw const BackupFileException(
        'Backup file picker is unavailable on this platform.',
      );
    }
  }

  @override
  Future<String?> pickBackupFile() async {
    if (!_isSupported) {
      throw const BackupFileException(
        'Backup file import is only supported on Android.',
      );
    }
    try {
      return await _channel.invokeMethod<String>('importJson');
    } on PlatformException catch (error) {
      throw BackupFileException(
        error.message ?? 'Could not read the selected backup file.',
      );
    } on MissingPluginException {
      throw const BackupFileException(
        'Backup file picker is unavailable on this platform.',
      );
    }
  }
}
