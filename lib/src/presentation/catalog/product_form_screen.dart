import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/catalog/product_editor_controller.dart';
import '../../application/catalog/products_controller.dart';
import '../../data/api/api_exception.dart';
import '../../data/catalog/price.dart';
import '../../data/catalog/product.dart';
import '../auth/sign_in_screen.dart' show urlOpenerProvider;
import '../error_messages.dart';
import '../routes.dart';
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
        messenger.showSnackBar(SnackBar(content: Text(l10n.productCreated)));
        context.pushReplacement(Routes.product(created.id));
      } else {
        await ref
            .read(productEditorProvider(widget.edited!.product.id).notifier)
            .save(_fields);
        messenger.showSnackBar(SnackBar(content: Text(l10n.productSaved)));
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
          if (_formFields.contains(key)) key: value,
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
            TextButton(
              onPressed: _busy || (!_isNew && !_isDirty) ? null : _save,
              child: Text(_isNew ? l10n.productCreate : l10n.productSave),
            ),
            if (edited != null)
              _ProductMenu(
                edited,
                enabled: !_busy,
                onDeleted: () => _leaving = true,
              ),
          ],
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
                subtitle: Text(_errorOf('status') ?? l10n.productPublishHint),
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
              const SizedBox(height: 16),
              Text(
                l10n.productPrice,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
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
            ],
          ),
        ),
      ),
    );
  }
}

/// A product the app cannot change: a variable product, or one changed
/// outside MadaCommerce. It can be seen and moved to the trash.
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
            color: compatibility.isCompatible
                ? theme.colorScheme.secondaryContainer
                : theme.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Text(
                    compatibility.isCompatible
                        ? l10n.productVariableNotice
                        : l10n.productIncompatibleNotice,
                  ),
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
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.productDeleted(name))),
      );
      onDeleted();
      if (context.mounted) {
        context.pop();
      }
    } on ApiException catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error.isConflict
                ? l10n.errorConflict
                : apiErrorMessage(l10n, error),
          ),
        ),
      );
    }
  }
}
