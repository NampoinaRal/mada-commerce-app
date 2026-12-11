import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/catalog/product_editor_controller.dart';
import '../../application/catalog/products_controller.dart';
import '../../application/catalog/taxonomies_controller.dart';
import '../../data/catalog/attribute.dart';
import '../../data/api/api_exception.dart';
import '../../data/catalog/price.dart';
import '../../data/catalog/product.dart';
import '../auth/sign_in_screen.dart' show urlOpenerProvider;
import '../dialogs.dart';
import '../error_messages.dart';
import '../routes.dart';
import '../media/choose_image.dart';
import 'categories_screen.dart' show CategoryPickerScreen;
import 'product_attribute_screen.dart';
import 'product_labels.dart';

/// Form of a new simple product, or of the product [id].
class ProductFormScreen extends ConsumerWidget {
  /// Creates the screen; [id] is null for a new product.
  const ProductFormScreen({super.key, this.id});

  final int? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = this.id;
    if (id == null) {
      return const _ProductForm(edited: null);
    }
    final l10n = AppLocalizations.of(context);
    final edited = ref.watch(productEditorProvider(id));

    return switch (edited) {
      // A new read of the product (saved, or reloaded after a conflict)
      // starts the form again from the stored values.
      AsyncData(:final value) when value.product.isEditable => _ProductForm(
        key: ObjectKey(value),
        edited: value,
      ),
      AsyncData(:final value) => _ReadOnlyProduct(value),
      AsyncError(:final error) => Scaffold(
        appBar: AppBar(title: Text(l10n.productEditTitle)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_message(l10n, error), textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () =>
                      ref.read(productEditorProvider(id).notifier).reload(),
                  child: Text(l10n.retry),
                ),
              ],
            ),
          ),
        ),
      ),
      _ => Scaffold(
        appBar: AppBar(title: Text(l10n.productEditTitle)),
        body: const Center(child: CircularProgressIndicator()),
      ),
    };
  }
}

String _message(AppLocalizations l10n, Object error) =>
    error is ApiException ? apiErrorMessage(l10n, error) : l10n.errorUnknown;

/// Fields of the API shown in the form.
const _formFields = {
  'type',
  'image_id',
  'gallery_ids',
  'category_ids',
  'attributes',
  'name',
  'status',
  'price_type',
  'regular_price',
  'sku',
  'short_description',
  'description',
};

class _ProductForm extends ConsumerStatefulWidget {
  const _ProductForm({super.key, required this.edited});

  /// The product as stored, or null for a new product.
  final EditedProduct? edited;

  @override
  ConsumerState<_ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends ConsumerState<_ProductForm> {
  final _form = GlobalKey<FormState>();
  late final ProductFields _initial =
      widget.edited?.fields ?? const ProductFields();
  late final _name = TextEditingController(text: _initial.name);
  late final _price = TextEditingController(text: _initial.regularPrice);
  late final _sku = TextEditingController(text: _initial.sku);
  late final _short = TextEditingController(text: _initial.shortDescription);
  late final _description = TextEditingController(text: _initial.description);
  late ProductStatus _status = _initial.status;
  late PriceType _priceType = _initial.priceType;
  late ProductType _type = _initial.type;
  late int? _imageId = _initial.imageId;
  late List<int> _galleryIds = _initial.galleryIds;
  late List<int> _categoryIds = _initial.categoryIds;
  late List<ProductAttribute> _attributes = _initial.attributes;

  /// Errors of the shop, by field, until the field is changed.
  Map<String, List<String>> _errors = const {};
  String? _failure;
  bool _busy = false;

  /// Whether the fields were checked once.
  bool _checked = false;

  /// Set when leaving on purpose, after saving or deleting.
  bool _leaving = false;

  bool get _isNew => widget.edited == null;

  ProductFields get _fields => ProductFields(
    type: _type,
    imageId: _imageId,
    galleryIds: _galleryIds,
    categoryIds: _categoryIds,
    attributes: _attributes,
    name: _name.text,
    status: _status,
    priceType: _priceType,
    regularPrice: _price.text,
    sku: _sku.text,
    shortDescription: _short.text,
    description: _description.text,
  );

  bool get _isDirty => _fields != _initial;

  @override
  void initState() {
    super.initState();
    for (final controller in [_name, _price, _sku, _short, _description]) {
      controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    for (final controller in [_name, _price, _sku, _short, _description]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _changed() => setState(() {});

  void _clearError(String field) {
    if (_errors.containsKey(field)) {
      setState(() => _errors = {..._errors}..remove(field));
    }
  }

  String? _errorOf(String field) => _errors[field]?.join('\n');

  /// Errors of the gallery, as a whole and for each image.
  String? get _galleryError {
    final messages = [
      for (final MapEntry(:key, :value) in _errors.entries)
        if (key == 'gallery_ids' || key.startsWith('gallery_ids.')) ...value,
    ];
    return messages.isEmpty ? null : messages.toSet().join('\n');
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _failure = null;
      _checked = true;
    });
    if (!_form.currentState!.validate()) {
      return;
    }
    setState(() => _busy = true);
    try {
      if (_isNew) {
        final created = await ref
            .read(productListProvider.notifier)
            .create(_fields);
        if (!mounted) {
          return;
        }
        _leaving = true;
        showMessageWith(messenger, l10n.productCreated);
        context.pushReplacement(Routes.product(created.id));
      } else {
        await ref
            .read(productEditorProvider(widget.edited!.product.id).notifier)
            .save(_fields);
        showMessageWith(messenger, l10n.productSaved);
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      if (error.isConflict) {
        await _conflict();
        return;
      }
      final errors = {
        for (final MapEntry(:key, :value) in error.fieldErrors.entries)
          // The gallery has an error per image: `gallery_ids.0`.
          if (_formFields.contains(key) || key.startsWith('gallery_ids.'))
            key: value,
      };
      setState(() {
        _errors = errors;
        _failure =
            errors.isNotEmpty && errors.length == error.fieldErrors.length
            ? l10n.productFixErrors
            : apiErrorMessage(l10n, error);
      });
    }
  }

  Future<void> _conflict() async {
    final l10n = AppLocalizations.of(context);
    final reload = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.productConflictTitle),
        content: Text(l10n.productConflictBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.productReload),
          ),
        ],
      ),
    );
    if (reload == true && mounted) {
      await ref
          .read(productEditorProvider(widget.edited!.product.id).notifier)
          .reload();
    }
  }

  Future<void> _leave() async {
    final l10n = AppLocalizations.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.productDiscardTitle),
        content: Text(l10n.productDiscardBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.productKeepEditing),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.productDiscard),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      _leaving = true;
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final edited = widget.edited;
    final price = normalizePrice(_price.text);

    return PopScope(
      canPop: _leaving || !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _leave();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNew ? l10n.productNewTitle : l10n.productEditTitle),
          actions: [
            if (edited != null)
              _ProductMenu(
                edited,
                enabled: !_busy,
                onDeleted: () => _leaving = true,
              ),
          ],
        ),
        bottomNavigationBar: SaveBar(
          label: _isNew ? l10n.productCreate : l10n.productSave,
          onPressed: _busy || (!_isNew && !_isDirty) ? null : _save,
        ),
        body: Form(
          key: _form,
          // After a first check, the messages follow what the member types.
          autovalidateMode: _checked
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (_failure != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    _failure!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              TextFormField(
                controller: _name,
                enabled: !_busy,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: l10n.productName,
                  errorText: _errorOf('name'),
                ),
                onChanged: (_) => _clearError('name'),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? l10n.productNameRequired
                    : null,
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.productPublishSwitch),
                subtitle: Text(
                  _errorOf('status') ??
                      (_isNew && _type == ProductType.variable
                          ? l10n.productPublishVariableHint
                          : l10n.productPublishHint),
                ),
                value: _status == ProductStatus.publish,
                onChanged: _busy
                    ? null
                    : (value) => setState(() {
                        _status = value
                            ? ProductStatus.publish
                            : ProductStatus.draft;
                        _errors = {..._errors}..remove('status');
                      }),
              ),
              if (_isNew) ...[
                const SizedBox(height: 16),
                Text(
                  l10n.productType,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                SegmentedButton<ProductType>(
                  segments: [
                    ButtonSegment(
                      value: ProductType.simple,
                      label: Text(l10n.productTypeSimple),
                    ),
                    ButtonSegment(
                      value: ProductType.variable,
                      label: Text(l10n.productTypeVariable),
                    ),
                  ],
                  selected: {_type},
                  onSelectionChanged: _busy
                      ? null
                      : (selected) => setState(() {
                          _type = selected.single;
                          _errors = {..._errors}..remove('type');
                        }),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.productTypeVariableHint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 16),
              Text(
                _type == ProductType.variable
                    ? l10n.productVariations
                    : l10n.productPrice,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (_type == ProductType.variable)
                _VariationsEntry(product: edited?.product, isDirty: _isDirty)
              else ...[
                SegmentedButton<PriceType>(
                  segments: [
                    ButtonSegment(
                      value: PriceType.fixed,
                      label: Text(l10n.productFixedPrice),
                    ),
                    ButtonSegment(
                      value: PriceType.onRequest,
                      label: Text(l10n.productOnRequest),
                    ),
                  ],
                  selected: {_priceType},
                  onSelectionChanged: _busy
                      ? null
                      : (selected) => setState(() {
                          _priceType = selected.single;
                          _errors = {..._errors}
                            ..remove('price_type')
                            ..remove('regular_price');
                        }),
                ),
                if (_errorOf('price_type') case final error?)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                if (_priceType == PriceType.fixed)
                  TextFormField(
                    controller: _price,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d\s]')),
                    ],
                    decoration: InputDecoration(
                      labelText: l10n.productAmount,
                      suffixText: 'Ar',
                      helperText: isValidPrice(price)
                          ? l10n.productAmountShown(formatPrice(price))
                          : l10n.productAmountHint,
                      errorText: _errorOf('regular_price'),
                    ),
                    onChanged: (_) => _clearError('regular_price'),
                    validator: (value) =>
                        isValidPrice(normalizePrice(value ?? ''))
                        ? null
                        : l10n.productAmountInvalid,
                  )
                else
                  Text(l10n.productOnRequestHint),
              ],
              const SizedBox(height: 24),
              TextFormField(
                controller: _sku,
                enabled: !_busy,
                decoration: InputDecoration(
                  labelText: l10n.productSku,
                  helperText: l10n.productSkuHint,
                  errorText: _errorOf('sku'),
                ),
                onChanged: (_) => _clearError('sku'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _short,
                enabled: !_busy,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: l10n.productShortDescription,
                  helperText: l10n.productShortDescriptionHint,
                  errorText: _errorOf('short_description'),
                  alignLabelWithHint: true,
                ),
                onChanged: (_) => _clearError('short_description'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _description,
                enabled: !_busy,
                minLines: 4,
                maxLines: 12,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: l10n.productDescription,
                  errorText: _errorOf('description'),
                  alignLabelWithHint: true,
                ),
                onChanged: (_) => _clearError('description'),
              ),
              const SizedBox(height: 24),
              Text(
                l10n.productImages,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              ImageField(
                label: l10n.productMainImage,
                imageId: _imageId,
                error: _errorOf('image_id'),
                onChanged: _busy
                    ? null
                    : (id) => setState(() {
                        _imageId = id;
                        _errors = {..._errors}..remove('image_id');
                      }),
              ),
              const SizedBox(height: 8),
              GalleryField(
                ids: _galleryIds,
                error: _galleryError,
                onChanged: _busy
                    ? null
                    : (ids) => setState(() {
                        _galleryIds = ids;
                        _errors = {..._errors}
                          ..removeWhere(
                            (key, _) => key.startsWith('gallery_ids'),
                          );
                      }),
              ),
              const SizedBox(height: 24),
              _CategoriesEntry(
                ids: _categoryIds,
                error: _errorOf('category_ids'),
                onChanged: _busy
                    ? null
                    : (ids) => setState(() {
                        _categoryIds = ids;
                        _errors = {..._errors}..remove('category_ids');
                      }),
              ),
              const SizedBox(height: 24),
              _AttributesEntry(
                attributes: _attributes,
                isVariable: _type == ProductType.variable,
                error: _errorOf('attributes'),
                onChanged: _busy
                    ? null
                    : (attributes) => setState(() {
                        _attributes = attributes;
                        _errors = {..._errors}..remove('attributes');
                      }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The variations of a variable product, opened on their own screen once
/// the product is saved: they follow its stored attributes.
class _VariationsEntry extends StatelessWidget {
  const _VariationsEntry({required this.product, required this.isDirty});

  /// The stored product, or null for a new one.
  final Product? product;
  final bool isDirty;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final product = this.product;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.productVariablePrice),
        if (product == null)
          Text(l10n.productVariationsAfterCreate)
        else
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.style_outlined),
            title: Text(l10n.productVariationsOpen),
            subtitle: Text(
              isDirty
                  ? l10n.productVariationsSaveFirst
                  : l10n.productVariationsSummary(product.variationIds.length),
            ),
            trailing: const Icon(Icons.chevron_right),
            enabled: !isDirty,
            onTap: () => context.push(Routes.variations(product.id)),
          ),
        Text(
          l10n.productVariationsPublishHint,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _CategoriesEntry extends ConsumerWidget {
  const _CategoriesEntry({
    required this.ids,
    required this.onChanged,
    this.error,
  });

  final List<int> ids;
  final ValueChanged<List<int>>? onChanged;
  final String? error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final names = {
      for (final category in ref.watch(categoriesProvider).value ?? const [])
        category.id: category.name,
    };
    final chosen = [for (final id in ids) names[id] ?? '…'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.productCategories,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.folder_outlined),
          title: Text(
            chosen.isEmpty ? l10n.productNoCategory : chosen.join(', '),
          ),
          subtitle: error == null
              ? null
              : Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
          trailing: const Icon(Icons.chevron_right),
          enabled: onChanged != null,
          onTap: () async {
            final picked = await Navigator.of(context).push<List<int>>(
              MaterialPageRoute(
                builder: (context) => CategoryPickerScreen(selected: ids),
              ),
            );
            if (picked != null) {
              onChanged?.call(picked);
            }
          },
        ),
      ],
    );
  }
}

class _AttributesEntry extends ConsumerWidget {
  const _AttributesEntry({
    required this.attributes,
    required this.isVariable,
    required this.onChanged,
    this.error,
  });

  final List<ProductAttribute> attributes;
  final bool isVariable;
  final ValueChanged<List<ProductAttribute>>? onChanged;
  final String? error;

  Future<void> _edit(BuildContext context, int index) async {
    final edit = await Navigator.of(context).push<AttributeEdit>(
      MaterialPageRoute(
        builder: (context) => ProductAttributeScreen(
          attribute: attributes[index],
          isVariable: isVariable,
        ),
      ),
    );
    if (edit == null) {
      return;
    }
    final attribute = edit.attribute;
    onChanged?.call([
      for (final (i, other) in attributes.indexed)
        if (i != index) other else ?attribute,
    ]);
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final used = {
      for (final attribute in attributes)
        if (attribute is GlobalProductAttribute) attribute.attributeId,
    };
    final available = [
      for (final attribute in ref.read(attributesProvider).value ?? const [])
        if (!used.contains(attribute.id)) attribute,
    ];
    final choice = await showModalBottomSheet<ProductAttribute>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final attribute in available)
              ListTile(
                title: Text(attribute.name),
                onTap: () => Navigator.pop(
                  context,
                  GlobalProductAttribute(
                    attributeId: attribute.id,
                    name: attribute.name,
                    variation: isVariable,
                  ),
                ),
              ),
            if (available.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(l10n.productNoGlobalAttribute),
              ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(l10n.productCustomAttribute),
              onTap: () => Navigator.pop(
                context,
                CustomProductAttribute(name: '', variation: isVariable),
              ),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) {
      return;
    }
    final edit = await Navigator.of(context).push<AttributeEdit>(
      MaterialPageRoute(
        builder: (context) => ProductAttributeScreen(
          attribute: choice,
          isVariable: isVariable,
          isNew: true,
        ),
      ),
    );
    if (edit?.attribute case final attribute?) {
      onChanged?.call([...attributes, attribute]);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    // Read ahead, for the choice of a new attribute.
    ref.watch(attributesProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.productAttributes,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          l10n.productAttributesHint,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        for (final (index, attribute) in attributes.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              attribute.name.isEmpty ? l10n.productUnnamed : attribute.name,
            ),
            subtitle: _AttributeSummary(attribute, isVariable: isVariable),
            trailing: const Icon(Icons.chevron_right),
            enabled: onChanged != null,
            onTap: () => _edit(context, index),
          ),
        TextButton.icon(
          onPressed: onChanged == null ? null : () => _add(context, ref),
          icon: const Icon(Icons.add),
          label: Text(l10n.productAddAttribute),
        ),
      ],
    );
  }
}

/// Values and flags of an attribute of a product, in one line.
class _AttributeSummary extends ConsumerWidget {
  const _AttributeSummary(this.attribute, {required this.isVariable});

  final ProductAttribute attribute;
  final bool isVariable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final attribute = this.attribute;
    final values = switch (attribute) {
      GlobalProductAttribute(:final attributeId, :final termIds) => () {
        final names = {
          for (final term
              in ref.watch(attributeTermsProvider(attributeId)).value ??
                  const <AttributeTerm>[])
            term.id: term.name,
        };
        return [for (final id in termIds) names[id] ?? '…'];
      }(),
      CustomProductAttribute(:final options) => options,
    };
    return Text(
      [
        if (values.isEmpty) l10n.productAttributeNoValue else values.join(', '),
        if (isVariable && attribute.variation)
          l10n.productAttributeForVariations,
        if (!attribute.visible) l10n.productAttributeHidden,
      ].join(' · '),
    );
  }
}

/// A product the app cannot change, because it was changed outside
/// MadaCommerce. It can be seen and moved to the trash.
class _ReadOnlyProduct extends StatelessWidget {
  const _ReadOnlyProduct(this.edited);

  final EditedProduct edited;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final product = edited.product;
    final compatibility = product.compatibility;

    return Scaffold(
      appBar: AppBar(
        title: Text(productName(l10n, product)),
        actions: [_ProductMenu(edited, enabled: true, onDeleted: () {})],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: theme.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Text(l10n.productIncompatibleNotice),
                  for (final reason in compatibility.reasons)
                    Text('• ${compatibilityReason(l10n, reason)}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.productPrice),
            subtitle: Text(productPriceLabel(l10n, product)),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.productPublishSwitch),
            subtitle: Text(
              product.status == ProductStatus.publish
                  ? l10n.productPublished
                  : l10n.productDraft,
            ),
          ),
          if (product.sku.isNotEmpty)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.productSku),
              subtitle: Text(product.sku),
            ),
        ],
      ),
    );
  }
}

/// Menu of a stored product: its page on the shop, and the trash.
class _ProductMenu extends ConsumerWidget {
  const _ProductMenu(
    this.edited, {
    required this.enabled,
    required this.onDeleted,
  });

  final EditedProduct edited;
  final bool enabled;

  /// Called once the product is in the trash, before leaving its screen.
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final product = edited.product;
    final page = product.status == ProductStatus.publish
        ? product.permalink
        : null;

    return PopupMenuButton<void Function()>(
      enabled: enabled,
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        if (page != null)
          PopupMenuItem(
            value: () => ref.read(urlOpenerProvider)(page),
            child: Text(l10n.productViewOnShop),
          ),
        PopupMenuItem(
          value: () => _delete(context, ref),
          child: Text(l10n.productDelete),
        ),
      ],
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final name = productName(l10n, edited.product);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.productDeleteTitle),
        content: Text(l10n.productDeleteBody(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.productDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(productEditorProvider(edited.product.id).notifier)
          .delete();
      showMessageWith(messenger, l10n.productDeleted(name));
      onDeleted();
      if (context.mounted) {
        context.pop();
      }
    } on ApiException catch (error) {
      showMessageWith(
        messenger,
        error.isConflict ? l10n.errorConflict : apiErrorMessage(l10n, error),
      );
    }
  }
}
