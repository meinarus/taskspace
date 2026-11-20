import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class BrightspaceStorage {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

class SecureBrightspaceStorage implements BrightspaceStorage {
  SecureBrightspaceStorage({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(resetOnError: false),
          );

  static const key = 'taskspace.brightspace.connection.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: key);

  @override
  Future<void> write(String value) => _storage.write(key: key, value: value);

  @override
  Future<void> delete() => _storage.delete(key: key);
}
