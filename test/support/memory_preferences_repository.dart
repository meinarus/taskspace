import 'dart:async';

import 'package:taskspace/data/repositories/preferences_repository.dart';
import 'package:taskspace/domain/models/app_preferences.dart';

class MemoryPreferencesRepository implements PreferencesRepository {
  MemoryPreferencesRepository([
    AppPreferences initial = AppPreferences.defaults,
  ]) : _current = initial;

  AppPreferences _current;
  final _changes = StreamController<AppPreferences>.broadcast();

  AppPreferences get current => _current;

  @override
  Future<AppPreferences> load({bool forceRefresh = false}) async => _current;

  @override
  Stream<AppPreferences> watch() => Stream.multi((controller) {
    controller.add(_current);
    final subscription = _changes.stream.listen(controller.add);
    controller.onCancel = subscription.cancel;
  });

  @override
  Future<void> save(AppPreferences preferences) async {
    _current = preferences;
    if (!_changes.isClosed) _changes.add(preferences);
  }

  @override
  Future<void> close() => _changes.close();
}
