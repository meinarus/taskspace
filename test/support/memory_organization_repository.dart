import 'dart:async';

import 'package:taskspace/data/repositories/organization_repository.dart';
import 'package:taskspace/domain/models/task_organization.dart';

class MemoryOrganizationRepository implements OrganizationRepository {
  final _items = <OrganizationKind, Map<int, OrganizationItem>>{
    for (final kind in OrganizationKind.values) kind: {},
  };
  final _changes = StreamController<OrganizationCatalog>.broadcast();
  int _nextId = 1;
  bool failWrites = false;

  OrganizationCatalog get catalog => OrganizationCatalog(
    _items.values.expand((items) => items.values).toList()
      ..sort((a, b) => a.name.compareTo(b.name)),
  );

  @override
  Stream<OrganizationCatalog> watchCatalog() => Stream.multi((controller) {
    controller.add(catalog);
    final subscription = _changes.stream.listen(controller.add);
    controller.onCancel = subscription.cancel;
  });

  @override
  Future<OrganizationCatalog> getCatalog() async => catalog;

  String _validate(OrganizationKind kind, String name, [int? id]) {
    if (failWrites) throw StateError('Storage unavailable');
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw OrganizationException('Enter a ${kind.singular} name.');
    }
    if (_items[kind]!.values.any(
      (item) =>
          item.id != id && item.name.toLowerCase() == trimmed.toLowerCase(),
    )) {
      throw OrganizationException(
        'A ${kind.singular} with this name already exists.',
      );
    }
    return trimmed;
  }

  @override
  Future<int> create(OrganizationKind kind, String name) async {
    final trimmed = _validate(kind, name);
    final id = _nextId++;
    _items[kind]![id] = OrganizationItem(id: id, name: trimmed, kind: kind);
    _changes.add(catalog);
    return id;
  }

  @override
  Future<void> ensureItems(
    OrganizationKind kind,
    Iterable<String> names,
  ) async {
    if (failWrites) throw StateError('Storage unavailable');
    final seen = <String>{
      for (final item in _items[kind]!.values) item.name.trim().toLowerCase(),
    };
    var changed = false;
    for (final rawName in names) {
      final trimmed = rawName.trim();
      if (trimmed.isEmpty) continue;
      final normalized = trimmed.toLowerCase();
      if (!seen.add(normalized)) continue;
      final id = _nextId++;
      _items[kind]![id] = OrganizationItem(id: id, name: trimmed, kind: kind);
      changed = true;
    }
    if (changed) _changes.add(catalog);
  }

  @override
  Future<void> rename(OrganizationKind kind, int id, String name) async {
    final trimmed = _validate(kind, name, id);
    _items[kind]![id] = OrganizationItem(id: id, name: trimmed, kind: kind);
    _changes.add(catalog);
  }

  @override
  Future<void> delete(OrganizationKind kind, int id) async {
    if (failWrites) throw StateError('Storage unavailable');
    _items[kind]!.remove(id);
    _changes.add(catalog);
  }

  void replaceAll(List<OrganizationItem> items) {
    for (final kind in OrganizationKind.values) {
      _items[kind]!.clear();
    }
    var maxId = 0;
    for (final item in items) {
      _items[item.kind]![item.id] = item;
      if (item.id > maxId) maxId = item.id;
    }
    if (maxId >= _nextId) _nextId = maxId + 1;
    _changes.add(catalog);
  }

  Future<void> close() => _changes.close();
}
