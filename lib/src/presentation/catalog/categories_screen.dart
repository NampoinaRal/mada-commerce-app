import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/catalog/taxonomies_controller.dart';
import '../../data/api/api_exception.dart';
import '../../data/catalog/category.dart';
import '../dialogs.dart';
import '../media/choose_image.dart';
import '../routes.dart';

/// The categories of the shop, as a tree.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final categories = ref.watch(categoriesProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.categoriesTitle)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.newCategory),
        icon: const Icon(Icons.add),
        label: Text(l10n.categoriesAdd),
      ),
      body: switch (categories) {
        AsyncError(:final error) => FailureView(
          error: error,
          onRetry: ref.read(categoriesProvider.notifier).reload,
        ),
        AsyncValue(:final value?) => RefreshIndicator(
          onRefresh: ref.read(categoriesProvider.notifier).reload,
          child: value.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(l10n.categoriesEmpty, textAlign: TextAlign.center),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 88),
                  children: [
                    for (final (:category, :depth) in categoryTree(value))
                      ListTile(
                        contentPadding: EdgeInsetsDirectional.only(
                          start: 16.0 + 24 * depth.clamp(0, 4),
                          end: 16,
                        ),
                        title: Text(category.name),
                        subtitle: Text(
                          l10n.categoryProducts(category.productCount),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push(Routes.category(category.id)),
                      ),
                  ],
                ),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

/// Form of a new category, or of the category [id].
class CategoryFormScreen extends ConsumerWidget {
  const CategoryFormScreen({super.key, this.id});

  final int? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final id = this.id;
    final categories = ref.watch(categoriesProvider);
    final resource = id == null
        ? null
        : ref.watch(categoryResourceProvider(id));
    final title = id == null ? l10n.categoryNewTitle : l10n.categoryEditTitle;

    final failure = categories.error ?? resource?.error;
    if (failure != null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: FailureView(
          error: failure,
          onRetry: () {
            ref.invalidate(categoriesProvider);
            if (id != null) {
              ref.invalidate(categoryResourceProvider(id));
            }
          },
        ),
      );
    }
    final all = categories.value;
    final current = resource?.value;
    if (all == null || (id != null && current == null)) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return _CategoryForm(
      key: ObjectKey(current),
      categories: all,
      category: current?.data,
      etag: current?.etag ?? '',
    );
  }
}

class _CategoryForm extends ConsumerStatefulWidget {
  const _CategoryForm({
    super.key,
    required this.categories,
    required this.category,
    required this.etag,
  });

  final List<Category> categories;
  final Category? category;
  final String etag;

  @override
  ConsumerState<_CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends ConsumerState<_CategoryForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.category?.name);
  late final _description = TextEditingController(
    text: widget.category?.description,
  );
  late int? _parent = widget.category?.parent;
  late int? _imageId = widget.category?.imageId;
  Map<String, List<String>> _errors = const {};
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(categoriesProvider.notifier);
    final category = widget.category;
    setState(() {
      _busy = true;
      _errors = const {};
    });
    try {
      if (category == null) {
        await controller.create(
          name: _name.text,
          parent: _parent,
          description: _description.text,
          imageId: _imageId,
        );
      } else {
        await controller.save(
          category.id,
          etag: widget.etag,
          changes: {
            if (_name.text.trim() != category.name) 'name': _name.text.trim(),
            if (_parent != category.parent) 'parent': _parent,
            if (_description.text != category.description)
              'description': _description.text,
            if (_imageId != category.imageId) 'image_id': _imageId,
          },
        );
      }
      if (mounted) {
        showMessage(
          context,
          category == null ? l10n.categoryCreated : l10n.categorySaved,
        );
        context.pop();
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      if (error.isConflict && category != null) {
        if (await confirmReload(context)) {
          ref.invalidate(categoryResourceProvider(category.id));
        }
        return;
      }
      if (error.fieldErrors.isNotEmpty) {
        setState(() => _errors = error.fieldErrors);
      } else if (mounted) {
        showMessage(context, failureMessage(l10n, error));
      }
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final category = widget.category!;
    if (!await confirm(
      context,
      title: l10n.categoryDeleteTitle,
      body: l10n.categoryDeleteBody(category.name),
      action: l10n.categoryDelete,
    )) {
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(categoriesProvider.notifier)
          .delete(category.id, etag: widget.etag);
      if (mounted) {
        showMessage(context, l10n.categoryDeleted(category.name));
        context.pop();
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _busy = false);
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
    final category = widget.category;
    // A category cannot be placed under itself or one of its sub-categories.
    final excluded = category == null
        ? const <int>{}
        : categoryWithDescendants(widget.categories, category.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          category == null ? l10n.categoryNewTitle : l10n.categoryEditTitle,
        ),
        actions: [
          if (category != null)
            IconButton(
              tooltip: l10n.categoryDelete,
              icon: const Icon(Icons.delete_outline),
              onPressed: _busy ? null : _delete,
            ),
        ],
      ),
      bottomNavigationBar: SaveBar(
        label: category == null ? l10n.productCreate : l10n.save,
        onPressed: _busy ? null : _save,
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_busy) const LinearProgressIndicator(),
            TextFormField(
              controller: _name,
              enabled: !_busy,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l10n.categoryName,
                errorText: _errors['name']?.join('\n'),
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? l10n.categoryNameRequired
                  : null,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int?>(
              initialValue: _parent,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l10n.categoryParent,
                errorText: _errors['parent']?.join('\n'),
              ),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(l10n.categoryTopLevel),
                ),
                for (final (:category, :depth) in categoryTree(
                  widget.categories,
                ))
                  if (!excluded.contains(category.id))
                    DropdownMenuItem(
                      value: category.id,
                      child: Text(
                        '${'— ' * depth}${category.name}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _parent = value),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _description,
              enabled: !_busy,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l10n.categoryDescription,
                errorText: _errors['description']?.join('\n'),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 16),
            ImageField(
              label: l10n.categoryImage,
              imageId: _imageId,
              error: _errors['image_id']?.join('\n'),
              onChanged: _busy ? null : (id) => setState(() => _imageId = id),
            ),
          ],
        ),
      ),
    );
  }
}

/// Chooses the categories of a product; returns the chosen IDs.
class CategoryPickerScreen extends ConsumerStatefulWidget {
  const CategoryPickerScreen({super.key, required this.selected});

  final List<int> selected;

  @override
  ConsumerState<CategoryPickerScreen> createState() =>
      _CategoryPickerScreenState();
}

class _CategoryPickerScreenState extends ConsumerState<CategoryPickerScreen> {
  late final Set<int> _selected = {...widget.selected};

  Future<void> _create() async {
    final l10n = AppLocalizations.of(context);
    final name = await askText(
      context,
      title: l10n.categoryPickerNew,
      label: l10n.categoryName,
      action: l10n.productCreate,
    );
    if (name == null || !mounted) {
      return;
    }
    try {
      final created = await ref
          .read(categoriesProvider.notifier)
          .create(name: name);
      setState(() => _selected.add(created.id));
    } on ApiException catch (error) {
      if (mounted) {
        final message = error.fieldErrors['name']?.join('\n');
        showMessage(context, message ?? failureMessage(l10n, error));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final categories = ref.watch(categoriesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.categoryPickerTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _selected.toList()),
            child: Text(l10n.attributeDone),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: Text(l10n.categoryPickerNew),
      ),
      body: switch (categories) {
        AsyncError(:final error) => FailureView(
          error: error,
          onRetry: ref.read(categoriesProvider.notifier).reload,
        ),
        AsyncValue(:final value?) =>
          value.isEmpty
              ? Center(child: Text(l10n.categoriesEmpty))
              : ListView(
                  padding: const EdgeInsets.only(bottom: 88),
                  children: [
                    for (final (:category, :depth) in categoryTree(value))
                      CheckboxListTile(
                        contentPadding: EdgeInsetsDirectional.only(
                          start: 16.0 + 24 * depth.clamp(0, 4),
                          end: 16,
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(category.name),
                        value: _selected.contains(category.id),
                        onChanged: (checked) => setState(
                          () => checked == true
                              ? _selected.add(category.id)
                              : _selected.remove(category.id),
                        ),
                      ),
                  ],
                ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}
