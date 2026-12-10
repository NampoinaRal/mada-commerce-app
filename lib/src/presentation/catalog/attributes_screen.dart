import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/catalog/taxonomies_controller.dart';
import '../../data/api/api_exception.dart';
import '../../data/catalog/attribute.dart';
import '../dialogs.dart';
import '../routes.dart';

/// The global attributes of the shop.
class AttributesScreen extends ConsumerWidget {
  const AttributesScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final name = await askText(
      context,
      title: l10n.attributeNewTitle,
      label: l10n.attributeName,
      action: l10n.productCreate,
    );
    if (name == null || !context.mounted) {
      return;
    }
    try {
      final created = await ref.read(attributesProvider.notifier).create({
        'name': name,
      });
      if (context.mounted) {
        showMessage(context, l10n.attributeCreated);
        context.push(Routes.attribute(created.id));
      }
    } on ApiException catch (error) {
      if (context.mounted) {
        final message = [
          ...?error.fieldErrors['name'],
          ...?error.fieldErrors['slug'],
        ].join('\n');
        showMessage(
          context,
          message.isEmpty ? failureMessage(l10n, error) : message,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final attributes = ref.watch(attributesProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.attributesTitle)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context, ref),
        icon: const Icon(Icons.add),
        label: Text(l10n.attributesAdd),
      ),
      body: switch (attributes) {
        AsyncError(:final error) => FailureView(
          error: error,
          onRetry: ref.read(attributesProvider.notifier).reload,
        ),
        AsyncValue(:final value?) => RefreshIndicator(
          onRefresh: ref.read(attributesProvider.notifier).reload,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  value.isEmpty ? l10n.attributesEmpty : l10n.attributesIntro,
                ),
              ),
              for (final attribute in value)
                ListTile(
                  title: Text(attribute.name),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(Routes.attribute(attribute.id)),
                ),
            ],
          ),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

/// A global attribute: its settings and its values.
class AttributeScreen extends ConsumerWidget {
  const AttributeScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final resource = ref.watch(attributeResourceProvider(id));

    return switch (resource) {
      AsyncData(:final value) => _AttributeView(
        key: ObjectKey(value),
        attribute: value.data,
        etag: value.etag ?? '',
      ),
      AsyncError(:final error) => Scaffold(
        appBar: AppBar(title: Text(l10n.attributesTitle)),
        body: FailureView(
          error: error,
          onRetry: () => ref.invalidate(attributeResourceProvider(id)),
        ),
      ),
      _ => Scaffold(
        appBar: AppBar(title: Text(l10n.attributesTitle)),
        body: const Center(child: CircularProgressIndicator()),
      ),
    };
  }
}

class _AttributeView extends ConsumerStatefulWidget {
  const _AttributeView({
    super.key,
    required this.attribute,
    required this.etag,
  });

  final Attribute attribute;
  final String etag;

  @override
  ConsumerState<_AttributeView> createState() => _AttributeViewState();
}

class _AttributeViewState extends ConsumerState<_AttributeView> {
  late final _name = TextEditingController(text: widget.attribute.name);
  late final _slug = TextEditingController(text: widget.attribute.slug);
  late AttributeOrder _order = widget.attribute.orderBy;
  late bool _archives = widget.attribute.hasArchives;
  Map<String, List<String>> _errors = const {};
  bool _busy = false;

  Attribute get _attribute => widget.attribute;

  Map<String, Object?> get _changes => {
    if (_name.text.trim() != _attribute.name) 'name': _name.text.trim(),
    if (_slug.text.trim() != _attribute.slug) 'slug': _slug.text.trim(),
    if (_order != _attribute.orderBy) 'order_by': _order.value,
    if (_archives != _attribute.hasArchives) 'has_archives': _archives,
  };

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    _slug.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _slug.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    if (_name.text.trim().isEmpty) {
      setState(
        () => _errors = {
          'name': [l10n.attributeNameRequired],
        },
      );
      return;
    }
    setState(() {
      _busy = true;
      _errors = const {};
    });
    try {
      await ref
          .read(attributesProvider.notifier)
          .save(_attribute.id, etag: widget.etag, changes: _changes);
      if (mounted) {
        showMessage(context, l10n.attributeSaved);
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      if (error.isConflict) {
        if (await confirmReload(context)) {
          ref.invalidate(attributeResourceProvider(_attribute.id));
        }
      } else if (error.fieldErrors.isNotEmpty) {
        setState(() => _errors = error.fieldErrors);
      } else if (mounted) {
        showMessage(context, failureMessage(l10n, error));
      }
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    if (!await confirm(
      context,
      title: l10n.attributeDeleteTitle,
      body: l10n.attributeDeleteBody(_attribute.name),
      action: l10n.delete,
    )) {
      return;
    }
    if (!mounted) {
      return;
    }
    try {
      await ref
          .read(attributesProvider.notifier)
          .delete(_attribute.id, etag: widget.etag);
      if (mounted) {
        showMessage(context, l10n.attributeDeleted(_attribute.name));
        context.pop();
      }
    } on ApiException catch (error) {
      if (mounted) {
        showMessage(
          context,
          error.isConflict ? l10n.errorConflict : failureMessage(l10n, error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final terms = ref.watch(attributeTermsProvider(_attribute.id));

    return Scaffold(
      appBar: AppBar(
        title: Text(_attribute.name),
        actions: [
          IconButton(
            tooltip: l10n.attributeDelete,
            icon: const Icon(Icons.delete_outline),
            onPressed: _busy ? null : _delete,
          ),
        ],
      ),
      bottomNavigationBar: SaveBar(
        label: l10n.save,
        onPressed: _busy || _changes.isEmpty ? null : _save,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => addTerm(context, ref, _attribute.id),
        icon: const Icon(Icons.add),
        label: Text(l10n.attributeAddValue),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          if (_busy) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              spacing: 16,
              children: [
                TextField(
                  controller: _name,
                  enabled: !_busy,
                  decoration: InputDecoration(
                    labelText: l10n.attributeName,
                    errorText: _errors['name']?.join('\n'),
                  ),
                ),
                TextField(
                  controller: _slug,
                  enabled: !_busy,
                  decoration: InputDecoration(
                    labelText: l10n.attributeSlug,
                    helperText: l10n.attributeSlugHint,
                    helperMaxLines: 3,
                    errorText: _errors['slug']?.join('\n'),
                  ),
                ),
                DropdownButtonFormField<AttributeOrder>(
                  initialValue: _order,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.attributeOrder),
                  items: [
                    for (final (order, label) in [
                      (AttributeOrder.custom, l10n.attributeOrderCustom),
                      (AttributeOrder.name, l10n.attributeOrderName),
                      (
                        AttributeOrder.nameNumeric,
                        l10n.attributeOrderNameNumeric,
                      ),
                      (AttributeOrder.creation, l10n.attributeOrderCreation),
                    ])
                      DropdownMenuItem(value: order, child: Text(label)),
                  ],
                  onChanged: _busy
                      ? null
                      : (order) => setState(() => _order = order!),
                ),
              ],
            ),
          ),
          SwitchListTile(
            title: Text(l10n.attributeArchives),
            subtitle: Text(l10n.attributeArchivesHint),
            value: _archives,
            onChanged: _busy
                ? null
                : (value) => setState(() => _archives = value),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              l10n.attributeValues,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ...switch (terms) {
            AsyncError(:final error) => [
              FailureView(
                error: error,
                onRetry: () =>
                    ref.invalidate(attributeTermsProvider(_attribute.id)),
              ),
            ],
            AsyncValue(:final value?) when value.isEmpty => [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(l10n.attributeNoValues),
              ),
            ],
            AsyncValue(:final value?) => [
              for (final term in value)
                ListTile(
                  title: Text(term.name),
                  onTap: () => _rename(term),
                  trailing: IconButton(
                    tooltip: l10n.termDeleteNamed(term.name),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _deleteTerm(term),
                  ),
                ),
            ],
            _ => [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
          },
        ],
      ),
    );
  }

  Future<void> _rename(AttributeTerm term) async {
    final l10n = AppLocalizations.of(context);
    final name = await askText(
      context,
      title: l10n.termRenameTitle,
      label: l10n.attributeName,
      action: l10n.save,
      initial: term.name,
    );
    if (name == null || name == term.name || !mounted) {
      return;
    }
    try {
      await ref
          .read(attributeTermsProvider(_attribute.id).notifier)
          .rename(term.id, name);
      if (mounted) {
        showMessage(context, l10n.termSaved);
      }
    } on ApiException catch (error) {
      if (mounted) {
        showMessage(
          context,
          error.fieldErrors['name']?.join('\n') ?? failureMessage(l10n, error),
        );
      }
    }
  }

  Future<void> _deleteTerm(AttributeTerm term) async {
    final l10n = AppLocalizations.of(context);
    if (!await confirm(
      context,
      title: l10n.termDeleteTitle,
      body: l10n.termDeleteBody(term.name),
      action: l10n.delete,
    )) {
      return;
    }
    if (!mounted) {
      return;
    }
    try {
      await ref
          .read(attributeTermsProvider(_attribute.id).notifier)
          .delete(term.id);
      if (mounted) {
        showMessage(context, l10n.termDeleted);
      }
    } on ApiException catch (error) {
      if (mounted) {
        showMessage(context, failureMessage(l10n, error));
      }
    }
  }
}

/// Asks for a new value of the attribute [attributeId] and creates it;
/// returns it, or null.
Future<AttributeTerm?> addTerm(
  BuildContext context,
  WidgetRef ref,
  int attributeId,
) async {
  final l10n = AppLocalizations.of(context);
  final name = await askText(
    context,
    title: l10n.attributeNewValue,
    label: l10n.attributeName,
    action: l10n.add,
  );
  if (name == null || !context.mounted) {
    return null;
  }
  try {
    final term = await ref
        .read(attributeTermsProvider(attributeId).notifier)
        .create(name);
    if (context.mounted) {
      showMessage(context, l10n.termAdded);
    }
    return term;
  } on ApiException catch (error) {
    if (context.mounted) {
      showMessage(
        context,
        error.fieldErrors['name']?.join('\n') ?? failureMessage(l10n, error),
      );
    }
    return null;
  }
}
