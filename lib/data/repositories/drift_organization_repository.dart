import 'package:drift/drift.dart';

import '../../domain/models/task_organization.dart';
import '../database/app_database.dart';
import 'organization_repository.dart';

class DriftOrganizationRepository implements OrganizationRepository {
  DriftOrganizationRepository(this._database);

  final AppDatabase _database;

  TableInfo<Table, dynamic> _table(OrganizationKind kind) => switch (kind) {
    OrganizationKind.subject => _database.subjects,
    OrganizationKind.folder => _database.folders,
    OrganizationKind.label => _database.labels,
  };

  Selectable<QueryRow> _catalogQuery() => _database.customSelect(
    'SELECT id, name, 0 AS kind FROM subjects '
    'UNION ALL SELECT id, name, 1 AS kind FROM folders '
    'UNION ALL SELECT id, name, 2 AS kind FROM labels '
    'ORDER BY name COLLATE NOCASE, id',
    readsFrom: {_database.subjects, _database.folders, _database.labels},
  );

  OrganizationCatalog _catalog(List<QueryRow> rows) => OrganizationCatalog(
    List.unmodifiable(
      rows.map(
        (row) => OrganizationItem(
          id: row.read<int>('id'),
          name: row.read<String>('name'),
          kind: OrganizationKind.values[row.read<int>('kind')],
        ),
      ),
    ),
  );

  @override
  Stream<OrganizationCatalog> watchCatalog() =>
      _catalogQuery().watch().map(_catalog);

  @override
  Future<OrganizationCatalog> getCatalog() async =>
      _catalog(await _catalogQuery().get());

  Future<String> _validateName(
    OrganizationKind kind,
    String name, [
    int? id,
  ]) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw OrganizationException('Enter a ${kind.singular} name.');
    }
    final matches = await _database
        .customSelect(
          'SELECT id FROM ${_table(kind).actualTableName} WHERE name = ? COLLATE NOCASE AND id != ?',
          variables: [Variable<String>(trimmed), Variable<int>(id ?? -1)],
        )
        .get();
    if (matches.isNotEmpty) {
      throw OrganizationException(
        'A ${kind.singular} with this name already exists.',
      );
    }
    return trimmed;
  }

  @override
  Future<int> create(OrganizationKind kind, String name) =>
      _database.transaction(() async {
        final trimmed = await _validateName(kind, name);
        final table = _table(kind);
        return _database.customInsert(
          'INSERT INTO ${table.actualTableName} (name) VALUES (?)',
          variables: [Variable<String>(trimmed)],
          updates: {table},
        );
      });

  @override
  Future<void> ensureItems(OrganizationKind kind, Iterable<String> names) =>
      _database.transaction(() async {
        final table = _table(kind);
        final existingRows = await _database
            .customSelect('SELECT name FROM ${table.actualTableName}')
            .get();
        final seen = <String>{
          for (final row in existingRows)
            row.read<String>('name').trim().toLowerCase(),
        };
        for (final rawName in names) {
          final trimmed = rawName.trim();
          if (trimmed.isEmpty) continue;
          final normalized = trimmed.toLowerCase();
          if (!seen.add(normalized)) continue;
          await _database.customInsert(
            'INSERT INTO ${table.actualTableName} (name) VALUES (?)',
            variables: [Variable<String>(trimmed)],
            updates: {table},
          );
        }
      });

  @override
  Future<void> rename(OrganizationKind kind, int id, String name) =>
      _database.transaction(() async {
        final trimmed = await _validateName(kind, name, id);
        final table = _table(kind);
        final changed = await _database.customUpdate(
          'UPDATE ${table.actualTableName} SET name = ? WHERE id = ?',
          variables: [Variable<String>(trimmed), Variable<int>(id)],
          updates: {table},
        );
        if (changed == 0) {
          throw OrganizationException(
            'This ${kind.singular} no longer exists.',
          );
        }
      });

  @override
  Future<void> delete(OrganizationKind kind, int id) async {
    final table = _table(kind);
    final deleted = await _database.customUpdate(
      'DELETE FROM ${table.actualTableName} WHERE id = ?',
      variables: [Variable<int>(id)],
      updates: {
        table,
        _database.tasks,
        _database.taskLabels,
        _database.classSchedules,
      },
      updateKind: UpdateKind.delete,
    );
    if (deleted == 0) {
      throw OrganizationException('This ${kind.singular} no longer exists.');
    }
  }
}
