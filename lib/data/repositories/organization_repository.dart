import '../../domain/models/task_organization.dart';

abstract class OrganizationRepository {
  Stream<OrganizationCatalog> watchCatalog();
  Future<OrganizationCatalog> getCatalog();
  Future<int> create(OrganizationKind kind, String name);
  Future<void> ensureItems(OrganizationKind kind, Iterable<String> names);
  Future<void> rename(OrganizationKind kind, int id, String name);
  Future<void> delete(OrganizationKind kind, int id);
}
