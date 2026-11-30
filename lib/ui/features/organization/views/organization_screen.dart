import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/task_organization.dart';
import '../view_models/organization_providers.dart';

class OrganizationScreen extends StatelessWidget {
  const OrganizationScreen({this.initialKind, super.key});

  final OrganizationKind? initialKind;

  @override
  Widget build(BuildContext context) {
    final initialIndex = initialKind == null
        ? 0
        : OrganizationKind.values.indexOf(initialKind!);
    return DefaultTabController(
      length: OrganizationKind.values.length,
      initialIndex: initialIndex,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Organization'),
          bottom: TabBar(
            tabs: OrganizationKind.values
                .map((kind) => Tab(text: kind.heading))
                .toList(),
          ),
        ),
        body: TabBarView(
          children: OrganizationKind.values
              .map((kind) => _GroupList(kind: kind))
              .toList(),
        ),
      ),
    );
  }
}

class _GroupList extends ConsumerWidget {
  const _GroupList({required this.kind});
  final OrganizationKind kind;

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    OrganizationItem item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${kind.singular}?'),
        content: Text(
          kind == OrganizationKind.subject
              ? 'Tasks will be kept with this subject removed. Any class schedules for this subject will be deleted.'
              : 'Tasks will be kept. This ${kind.singular} will be removed from them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final deleted = await ref
        .read(organizationActionsProvider.notifier)
        .delete(item);
    if (!deleted && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not delete. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(organizationCatalogProvider);
    final busy = ref.watch(organizationActionsProvider).isLoading;
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: busy || !catalog.hasValue
                        ? null
                        : () => showOrganizationEditor(context, kind),
                    icon: const Icon(Icons.add),
                    label: Text('New ${kind.singular}'),
                  ),
                ),
              ),
              Expanded(
                child: catalog.when(
                  data: (catalog) {
                    final items = catalog.ofKind(kind);
                    if (items.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'No ${kind.heading.toLowerCase()} yet.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: items.length,
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return ListTile(
                          title: Text(
                            item.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => context.push(
                            '/organization/${kind.name}/${item.id}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Rename ${item.name}',
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: busy
                                    ? null
                                    : () => showOrganizationEditor(
                                        context,
                                        kind,
                                        item: item,
                                      ),
                              ),
                              IconButton(
                                tooltip: 'Delete ${item.name}',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: busy
                                    ? null
                                    : () => _delete(context, ref, item),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stackTrace) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Could not load organization.'),
                        TextButton(
                          onPressed: () =>
                              ref.invalidate(organizationCatalogProvider),
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showOrganizationEditor(
  BuildContext context,
  OrganizationKind kind, {
  OrganizationItem? item,
}) => showDialog<void>(
  context: context,
  builder: (context) => _OrganizationEditor(kind: kind, item: item),
);

class _OrganizationEditor extends ConsumerStatefulWidget {
  const _OrganizationEditor({required this.kind, this.item});
  final OrganizationKind kind;
  final OrganizationItem? item;

  @override
  ConsumerState<_OrganizationEditor> createState() =>
      _OrganizationEditorState();
}

class _OrganizationEditorState extends ConsumerState<_OrganizationEditor> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  bool _attempted = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (ref.read(organizationActionsProvider).isLoading ||
        !_formKey.currentState!.validate()) {
      return;
    }
    _attempted = true;
    final saved = await ref
        .read(organizationActionsProvider.notifier)
        .save(widget.kind, _name.text, id: widget.item?.id);
    if (saved && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(organizationActionsProvider);
    return PopScope(
      canPop: !state.isLoading,
      child: AlertDialog(
        title: Text(
          '${widget.item == null ? 'New' : 'Rename'} ${widget.kind.singular}',
        ),
        content: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _name,
                  autofocus: true,
                  enabled: !state.isLoading,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Name'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a name.'
                      : null,
                  onFieldSubmitted: (_) => _save(),
                ),
                if (_attempted && state.hasError) ...[
                  const SizedBox(height: 12),
                  Text(
                    organizationError(state.error),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: state.isLoading ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: state.isLoading ? null : _save,
            child: Text(state.isLoading ? 'Saving…' : 'Save'),
          ),
        ],
      ),
    );
  }
}
