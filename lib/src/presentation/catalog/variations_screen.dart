import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/catalog/product_editor_controller.dart';
import '../../application/catalog/taxonomies_controller.dart';
import '../../application/catalog/variations_controller.dart';
import '../../data/api/api_exception.dart';
import '../../data/catalog/attribute.dart';
import '../../data/catalog/price.dart';
import '../../data/catalog/product.dart';
import '../../data/catalog/variation.dart';
import '../dialogs.dart';
import '../media/choose_image.dart';
import '../media/media_image.dart';
import '../routes.dart';
import 'product_labels.dart';

/// Names of the values of [attribute] the product uses, by term ID or
/// option, in the order of the shop.
List<(Object, String)> _choices(WidgetRef ref, ProductAttribute attribute) =>
    switch (attribute) {
      GlobalProductAttribute(:final attributeId, :final termIds) => [
        for (final term
            in ref.watch(attributeTermsProvider(attributeId)).value ??
                const <AttributeTerm>[])
          if (termIds.contains(term.id)) (term.id, term.name),
      ],
      CustomProductAttribute(:final options) => [
        for (final option in options) (option, option),
      ],
    };

/// Name of the value [value] of [attribute], also when the product no
/// longer uses it.
String _valueName(WidgetRef ref, ProductAttribute attribute, Object value) =>
    switch ((attribute, value)) {
      (GlobalProductAttribute(:final attributeId), final int termId) =>
        ref
                .watch(attributeTermsProvider(attributeId))
                .value
                ?.where((term) => term.id == termId)
                .firstOrNull
                ?.name ??
            '…',
      (_, final String option) => option,
      _ => '…',
    };

/// Name of [variation], from the values of its attributes.
String variationName(
  AppLocalizations l10n,
  WidgetRef ref,
  Variation variation,
  List<ProductAttribute> attributes,
) => attributes
    .map((attribute) {
      final value = switch (variation.valueOf(attribute)) {
        VariationValue(:final int termId) => termId,
        VariationValue(:final String option) => option,
        _ => null,
      };
      return l10n.variationValue(
        attribute.name,
        value == null ? l10n.variationAny : _valueName(ref, attribute, value),
      );
    })
    .join(' · ');

String _variationPrice(AppLocalizations l10n, Variation variation) =>
    switch ((variation.priceType, variation.regularPrice)) {
      (PriceType.onRequest, _) => l10n.productPriceOnRequest,
      (_, final String price) => formatPrice(price),
      _ => '—',
    };

/// The variations of the variable product [productId].
class VariationsScreen extends ConsumerWidget {
  const VariationsScreen({super.key, required this.productId});

  final int productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final product = ref.watch(productEditorProvider(productId));
    final variations = ref.watch(variationsProvider(productId));
    final attributes = product.value?.product.variationAttributes ?? const [];

    final failure = product.error ?? variations.error;
    final Widget body;
    if (failure != null) {
      body = FailureView(
        error: failure,
        onRetry: () {
          ref.invalidate(productEditorProvider(productId));
          ref.invalidate(variationsProvider(productId));
        },
      );
    } else if (product.value == null || variations.value == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (attributes.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(24),
        child: Text(l10n.variationsNoAttribute, textAlign: TextAlign.center),
      );
    } else {
      final list = variations.value!;
      body = RefreshIndicator(
        onRefresh: ref.read(variationsProvider(productId).notifier).reload,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                list.isEmpty ? l10n.variationsEmpty : l10n.variationsIntro,
              ),
            ),
            for (final variation in list)
              _VariationTile(variation, attributes: attributes),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          product.value == null
              ? l10n.variationsTitle
              : productName(l10n, product.value!.product),
        ),
      ),
      floatingActionButton: attributes.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.push(Routes.newVariation(productId)),
              icon: const Icon(Icons.add),
              label: Text(l10n.variationsAdd),
            ),
      body: body,
    );
  }
}

class _VariationTile extends ConsumerWidget {
  const _VariationTile(this.variation, {required this.attributes});

  final Variation variation;
  final List<ProductAttribute> attributes;

  Future<void> _delete(BuildContext context, WidgetRef ref, String name) async {
    final l10n = AppLocalizations.of(context);
    if (!await confirm(
      context,
      title: l10n.variationDeleteTitle,
      body: l10n.variationDeleteBody(name),
      action: l10n.variationDelete,
    )) {
      return;
    }
    try {
      await ref
          .read(variationsProvider(variation.parentId).notifier)
          .delete(variation.id);
      if (context.mounted) {
        showMessage(context, l10n.variationDeleted);
      }
    } on ApiException catch (error) {
      if (context.mounted) {
        showMessage(context, failureMessage(l10n, error));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final error = Theme.of(context).colorScheme.error;
    final name = variationName(l10n, ref, variation, attributes);

    return ListTile(
      leading: MediaThumbnail(id: variation.imageId, size: 48),
      title: Text(name),
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: _variationPrice(l10n, variation)),
            if (variation.sku.isNotEmpty) TextSpan(text: ' · ${variation.sku}'),
            if (!variation.enabled)
              TextSpan(text: ' · ${l10n.variationDisabled}'),
            if (!variation.isValid) ...[
              TextSpan(
                text: ' · ${l10n.variationInvalid}',
                style: TextStyle(color: error),
              ),
              for (final reason in variation.reasons)
                TextSpan(
                  text: '\n${compatibilityReason(l10n, reason)}',
                  style: TextStyle(color: error),
                ),
            ],
          ],
        ),
      ),
      isThreeLine: !variation.isValid,
      onTap: () =>
          context.push(Routes.variation(variation.parentId, variation.id)),
      trailing: IconButton(
        tooltip: l10n.variationDeleteNamed(name),
        icon: const Icon(Icons.delete_outline),
        onPressed: () => _delete(context, ref, name),
      ),
    );
  }
}

/// Form of a new variation of [productId], or of the variation [id].
class VariationFormScreen extends ConsumerWidget {
  const VariationFormScreen({super.key, required this.productId, this.id});

  final int productId;
  final int? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final id = this.id;
    final product = ref.watch(productEditorProvider(productId));
    final resource = id == null
        ? null
        : ref.watch(variationResourceProvider((productId, id)));
    final title = id == null ? l10n.variationNewTitle : l10n.variationEditTitle;

    final failure = product.error ?? resource?.error;
    if (failure != null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: FailureView(
          error: failure,
          onRetry: () {
            ref.invalidate(productEditorProvider(productId));
            if (id != null) {
              ref.invalidate(variationResourceProvider((productId, id)));
            }
          },
        ),
      );
    }
    final edited = product.value;
    final current = resource?.value;
    if (edited == null || (id != null && current == null)) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return _VariationForm(
      key: ObjectKey(current),
      product: edited.product,
      variation: current?.data,
      etag: current?.etag ?? '',
    );
  }
}

class _VariationForm extends ConsumerStatefulWidget {
  const _VariationForm({
    super.key,
    required this.product,
    required this.variation,
    required this.etag,
  });

  final Product product;
  final Variation? variation;
  final String etag;

  @override
  ConsumerState<_VariationForm> createState() => _VariationFormState();
}

class _VariationFormState extends ConsumerState<_VariationForm> {
  final _form = GlobalKey<FormState>();
  late final List<ProductAttribute> _attributes =
      widget.product.variationAttributes;
  late final VariationFields _initial = widget.variation == null
      ? const VariationFields()
      : VariationFields.of(widget.variation!, _attributes);
  late Map<int, Object?> _values = {..._initial.values};
  late PriceType _priceType = _initial.priceType;
  late final _price = TextEditingController(text: _initial.regularPrice);
  late final _sku = TextEditingController(text: _initial.sku);
  late int? _imageId = _initial.imageId;
  Map<String, List<String>> _errors = const {};
  String? _failure;
  bool _busy = false;
  bool _checked = false;

  VariationFields get _fields => VariationFields(
    values: _values,
    priceType: _priceType,
    regularPrice: _price.text,
    sku: _sku.text,
    imageId: _imageId,
  );

  @override
  void dispose() {
    _price.dispose();
    _sku.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _checked = true;
      _failure = null;
    });
    if (!_form.currentState!.validate()) {
      return;
    }
    final controller = ref.read(variationsProvider(widget.product.id).notifier);
    final variation = widget.variation;
    setState(() => _busy = true);
    try {
      if (variation == null) {
        await controller.create(_fields.creation(_attributes));
      } else {
        await controller.save(
          variation.id,
          etag: widget.etag,
          changes: _fields.changesFrom(_initial, _attributes),
        );
      }
      if (mounted) {
        showMessage(
          context,
          variation == null ? l10n.variationAdded : l10n.variationSaved,
        );
        context.pop();
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      if (error.isConflict && variation != null) {
        if (await confirmReload(context)) {
          ref.invalidate(
            variationResourceProvider((widget.product.id, variation.id)),
          );
        }
        return;
      }
      setState(() {
        _errors = error.fieldErrors;
        _failure = error.fieldErrors.isEmpty
            ? failureMessage(l10n, error)
            : error.fieldErrors['attributes']?.join('\n') ??
                  l10n.productFixErrors;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final price = normalizePrice(_price.text);
    final errorColor = Theme.of(context).colorScheme.error;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.variation == null
              ? l10n.variationNewTitle
              : l10n.variationEditTitle,
        ),
      ),
      bottomNavigationBar: SaveBar(
        label: widget.variation == null ? l10n.add : l10n.save,
        onPressed: _busy ? null : _save,
      ),
      body: Form(
        key: _form,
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
                child: Text(_failure!, style: TextStyle(color: errorColor)),
              ),
            for (final (index, attribute) in _attributes.indexed) ...[
              DropdownButtonFormField<Object?>(
                initialValue: _values[index],
                isExpanded: true,
                decoration: InputDecoration(labelText: attribute.name),
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(l10n.variationAnyValue(attribute.name)),
                  ),
                  for (final (value, label) in _choices(ref, attribute))
                    DropdownMenuItem(value: value, child: Text(label)),
                  // A value no longer used by the product stays shown.
                  if (_values[index] case final Object value
                      when !_choices(
                        ref,
                        attribute,
                      ).any((choice) => choice.$1 == value))
                    DropdownMenuItem(
                      value: value,
                      child: Text(_valueName(ref, attribute, value)),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) =>
                          setState(() => _values = {..._values, index: value}),
              ),
              const SizedBox(height: 16),
            ],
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
                  : (selected) => setState(() => _priceType = selected.single),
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
                  errorText: _errors['regular_price']?.join('\n'),
                ),
                onChanged: (_) => setState(() {}),
                validator: (value) => isValidPrice(normalizePrice(value ?? ''))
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
                errorText: _errors['sku']?.join('\n'),
              ),
            ),
            const SizedBox(height: 16),
            ImageField(
              label: l10n.variationImage,
              imageId: _imageId,
              error: _errors['image_id']?.join('\n'),
              onChanged: _busy
                  ? null
                  : (id) => setState(() {
                      _imageId = id;
                      _errors = {..._errors}..remove('image_id');
                    }),
            ),
            Text(
              l10n.variationImageHint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
