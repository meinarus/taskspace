import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/models/app_preferences.dart';

abstract class PreferencesRepository {
  Future<AppPreferences> load();
  Stream<AppPreferences> watch();
  Future<void> save(AppPreferences preferences);
  Future<void> close();
}

class FilePreferencesRepository implements PreferencesRepository {
  FilePreferencesRepository({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directoryProvider;
  final _changes = StreamController<AppPreferences>.broadcast();
  AppPreferences _current = AppPreferences.defaults;
  bool _loaded = false;

  Future<File?> _file() async {
    try {
      final dir = await _directoryProvider();
      await dir.create(recursive: true);
      return File(p.join(dir.path, 'app_preferences.json'));
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } on FileSystemException {
      return null;
    } on Error {
      return null;
    }
  }

  @override
  Future<AppPreferences> load() async {
    if (_loaded) return _current;
    _loaded = true;
    final file = await _file();
    if (file == null) return _current;
    try {
      if (await file.exists()) {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _current = AppPreferences.fromJson(decoded);
        }
      }
    } on Object {
      // Fall back safely to defaults on unreadable or corrupted preferences.
    }
    return _current;
  }

  @override
  Stream<AppPreferences> watch() => Stream.multi((controller) {
    controller.add(_current);
    final subscription = _changes.stream.listen(controller.add);
    if (!_loaded) {
      unawaited(
        load().then((loaded) {
          if (!controller.isClosed) controller.add(loaded);
        }),
      );
    }
    controller.onCancel = subscription.cancel;
  });

  @override
  Future<void> save(AppPreferences preferences) async {
    _loaded = true;
    _current = preferences;
    if (!_changes.isClosed) _changes.add(preferences);
    final file = await _file();
    if (file == null) return;
    try {
      await file.writeAsString(jsonEncode(preferences.toJson()));
    } on FileSystemException {
      // Keep the in-memory preference active if disk persistence fails.
    }
  }

  @override
  Future<void> close() => _changes.close();
}
