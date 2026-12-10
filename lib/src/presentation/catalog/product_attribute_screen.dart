import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/catalog/taxonomies_controller.dart';
import '../../data/catalog/attribute.dart';
import '../dialogs.dart';
import 'attributes_screen.dart' show addTerm;

/// Result of the attribute editor: the attribute, or null when the member
/// removed it from the product. Closing the editor returns no result.
typedef AttributeEdit = ({ProductAttribute? attribute});

/// Edits one attribute of a product: the values it uses, and whether they
/// are shown and make variations.
class ProductAttributeScreen extends ConsumerStatefulWidget {
  const ProductAttributeScreen({
    super.key,
    required this.attribute,
    required this.isVariable,
    this.isNew = false,
  });

  final ProductAttribute attribute;

  /// Whether the product makes variations.
  final bool isVariable;

  /// Whether it is being added to the product.
  final bool isNew;

  @override
  ConsumerState<ProductAttributeScreen> createState() =>
      _ProductAttributeScreenState();
}

class _ProductAttributeScreenState
    extends ConsumerState<ProductAttributeScreen> {
  late ProductAttribute _attribute = widget.attribute;
  late final _name = TextEditingController(text: widget.attribute.name);
  final _option = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _option.dispose();
    super.dispose();
  }

  void _done() {
    final l10n = AppLocalizations.of(context);
    var attribute = _attribute;
    if (attribute is CustomProductAttribute) {
      if (_option.text.trim().isNotEmpty) {
        attribute = _withOption(attribute);
      }
      attribute = attribute.withValues(name: _name.text.trim());
      if (attribute.name.isEmpty) {
        setState(() => _error = l10n.attributeNameRequired);
        return;
      }
    }
    if (attribute.isEmpty) {
      setState(() => _error = l10n.attributeChooseValue);
      return;
    }
    Navigator.pop<AttributeEdit>(context, (attribute: attribute));
  }

  CustomProductAttribute _withOption(CustomProductAttribute attribute) {
    final option = _option.text.trim();
    _option.clear();
    if (option.isEmpty || attribute.options.contains(option)) {
      return attribute;
    }
    return attribute.withValues(options: [...attribute.options, option]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final attribute = _attribute;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          attribute is GlobalProductAttribute
              ? attribute.name
              : l10n.productCustomAttribute,
        ),
        actions: [
          TextButton(onPressed: _done, child: Text(l10n.attributeDone)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ...switch (attribute) {
            GlobalProductAttribute() => _globalValues(attribute),
            CustomProductAttribute() => _customValues(attribute),
          },
          const Divider(),
          SwitchListTile(
            title: Text(l10n.attributeVisible),
            value: attribute.visible,
            onChanged: (value) => setState(
              () => _attribute = attribute.withFlags(visible: value),
            ),
          ),
          if (widget.isVariable)
            SwitchListTile(
              title: Text(l10n.attributeForVariations),
              subtitle: Text(l10n.attributeForVariationsHint),
              value: attribute.variation,
              onChanged: (value) => setState(
                () => _attribute = attribute.withFlags(variation: value),
              ),
            ),
          if (!widget.isNew)
            Padding(
              padding: const EdgeInsets.all(16),
              child: OutlinedButton.icon(
                onPressed: () =>
                    Navigator.pop<AttributeEdit>(context, (attribute: null)),
                icon: const Icon(Icons.remove_circle_outline),
                label: Text(l10n.attributeRemove),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _globalValues(GlobalProductAttribute attribute) {
    final l10n = AppLocalizations.of(context);
    final terms = ref.watch(attributeTermsProvider(attribute.attributeId));

    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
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
                ref.invalidate(attributeTermsProvider(attribute.attributeId)),
          ),
        ],
        AsyncValue(:final value?) => [
          if (value.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l10n.attributeNoValues),
            ),
          for (final term in value)
            CheckboxListTile(
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(term.name),
              value: attribute.termIds.contains(term.id),
              onChanged: (checked) => setState(() {
                _error = null;
                _attribute = attribute.withTerms(
                  checked == true
                      ? [...attribute.termIds, term.id]
                      : [
                          for (final id in attribute.termIds)
                            if (id != term.id) id,
                        ],
                );
              }),
            ),
        ],
        _ => [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      },
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () async {
              final term = await addTerm(context, ref, attribute.attributeId);
              if (term != null && mounted) {
                final current = _attribute as GlobalProductAttribute;
                setState(() {
                  _error = null;
                  _attribute = current.withTerms([...current.termIds, term.id]);
                });
              }
            },
            icon: const Icon(Icons.add),
            label: Text(l10n.attributeAddValue),
          ),
        ),
      ),
    ];
  }

  List<Widget> _customValues(CustomProductAttribute attribute) {
    final l10n = AppLocalizations.of(context);
    void add() => setState(() {
      _error = null;
      _attribute = _withOption(attribute);
    });

    return [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.attributeName),
            ),
            Text(
              l10n.attributeValues,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in attribute.options)
                  InputChip(
                    label: Text(option),
                    deleteButtonTooltipMessage: l10n.attributeRemoveValue(
                      option,
                    ),
                    onDeleted: () => setState(
                      () => _attribute = attribute.withValues(
                        options: [
                          for (final other in attribute.options)
                            if (other != option) other,
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _option,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: l10n.attributeNewValue,
                      helperText: l10n.attributeCustomValuesHint,
                    ),
                    onSubmitted: (_) => add(),
                  ),
                ),
                IconButton(
                  tooltip: l10n.attributeAddValue,
                  onPressed: add,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ],
        ),
      ),
    ];
  }
}
