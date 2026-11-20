enum OrganizationKind {
  subject('subject', 'Subjects'),
  folder('folder', 'Folders'),
  label('label', 'Labels');

  const OrganizationKind(this.singular, this.heading);
  final String singular;
  final String heading;
}

class OrganizationItem {
  const OrganizationItem({
    required this.id,
    required this.name,
    required this.kind,
  });

  final int id;
  final String name;
  final OrganizationKind kind;
}

class OrganizationCatalog {
  const OrganizationCatalog([this.items = const []]);

  final List<OrganizationItem> items;

  List<OrganizationItem> ofKind(OrganizationKind kind) =>
      items.where((item) => item.kind == kind).toList();

  String? nameOf(OrganizationKind kind, int? id) {
    for (final item in items) {
      if (item.kind == kind && item.id == id) return item.name;
    }
    return null;
  }
}

class OrganizationException implements Exception {
  const OrganizationException(this.message);
  final String message;
}
