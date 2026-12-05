import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/models/app_preferences.dart';

abstract class PreferencesRepository {
  Future<AppPreferences> load({bool forceRefresh = false});
  Stream<AppPreferences> watch();
  Future<void> save(AppPreferences preferences);
  Future<void> close();
}

class FilePreferencesRepository implements PreferencesRepository {
  FilePreferencesRepository({Future<Directory> Function()? directoryProvider})
    : _explicitDirectoryProvider = directoryProvider;

  final Future<Directory> Function()? _explicitDirectoryProvider;
  final _changes = StreamController<AppPreferences>.broadcast();
  AppPreferences _current = AppPreferences.defaults;
  bool _loaded = false;
  Future<AppPreferences>? _loadFuture;
  int _saveGeneration = 0;

  Future<File?> _file() async {
    final explicitProvider = _explicitDirectoryProvider;
    if (explicitProvider == null &&
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }
    try {
      final dir = await (explicitProvider ?? getApplicationSupportDirectory)();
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
  Future<AppPreferences> load({bool forceRefresh = false}) {
    if (!forceRefresh && _loaded) {
      return Future<AppPreferences>.value(_current);
    }
    if (!forceRefresh && _loadFuture != null) {
      return _loadFuture!;
    }
    final startGeneration = _saveGeneration;
    late final Future<AppPreferences> future;
    future = _loadFromDisk(startGeneration).whenComplete(() {
      if (identical(_loadFuture, future)) {
        _loadFuture = null;
      }
    });
    _loadFuture = future;
    return future;
  }

  Future<AppPreferences> _loadFromDisk(int startGeneration) async {
    final file = await _file();
    var loaded = _current;
    if (file != null) {
      try {
        if (await file.exists()) {
          final raw = await file.readAsString();
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            loaded = AppPreferences.fromJson(decoded);
          }
        }
      } on Object {
        // Fall back safely to current/defaults on unreadable or corrupted data.
      }
    }
    if (_saveGeneration != startGeneration) {
      return _current;
    }
    final changed = loaded != _current || !_loaded;
    _current = loaded;
    _loaded = true;
    if (changed && !_changes.isClosed) {
      _changes.add(_current);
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
    _saveGeneration++;
    _loaded = true;
    _loadFuture = null;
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
