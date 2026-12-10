/// Variations of a variable product (`/products/{id}/variations`).
library;

import 'attribute.dart';
import 'price.dart';
import 'product.dart';

/// The value of one attribute for a variation: a term of a global attribute,
/// an option of a custom attribute, or null for any value.
class VariationValue {
  const VariationValue.global(int this.attributeId, this.termId)
    : name = null,
      option = null;

  const VariationValue.custom(String this.name, this.option)
    : attributeId = null,
      termId = null;

  factory VariationValue.fromJson(Object? json) {
    final map = json as Map<String, dynamic>;
    if (map['attribute_id'] case final int id) {
      return VariationValue.global(id, map['term_id'] as int?);
    }
    return VariationValue.custom(
      map['name'] as String? ?? '',
      map['option'] as String?,
    );
  }

  final int? attributeId;
  final int? termId;
  final String? name;
  final String? option;

  /// Whether it is the value of the product attribute [attribute].
  bool isFor(ProductAttribute attribute) => switch (attribute) {
    GlobalProductAttribute(:final attributeId) =>
      this.attributeId == attributeId,
    CustomProductAttribute(:final name) =>
      this.name != null && this.name == name,
  };

  Map<String, Object?> toJson() => attributeId != null
      ? {'attribute_id': attributeId, 'term_id': termId}
      : {'name': name, 'option': option};
}

class Variation {
  const Variation({
    required this.id,
    required this.parentId,
    this.enabled = true,
    this.values = const [],
    this.sku = '',
    this.priceType,
    this.regularPrice,
    this.imageId,
    this.isValid = true,
    this.reasons = const [],
  });

  factory Variation.fromJson(Object? json) {
    final map = json as Map<String, dynamic>;
    return Variation(
      id: map['id'] as int,
      parentId: map['parent_id'] as int? ?? 0,
      enabled: map['enabled'] as bool? ?? true,
      values: [
        for (final value in map['attributes'] as List? ?? const [])
          VariationValue.fromJson(value),
      ],
      sku: map['sku'] as String? ?? '',
      priceType: PriceType.parse(map['price_type']),
      regularPrice: switch (map['regular_price']) {
        final String price when price.isNotEmpty => price,
        _ => null,
      },
      imageId: switch (map['image_id']) {
        final int id when id > 0 => id,
        _ => null,
      },
      isValid: map['is_valid'] as bool? ?? true,
      reasons: [
        for (final reason in map['reasons'] as List? ?? const [])
          reason as String,
      ],
    );
  }

  final int id;
  final int parentId;
  final bool enabled;
  final List<VariationValue> values;
  final String sku;
  final PriceType? priceType;
  final String? regularPrice;

  /// Image shown when a buyer chooses this variation.
  final int? imageId;

  /// Whether it follows the rules of the catalogue: only valid variations
  /// can be bought.
  final bool isValid;
  final List<String> reasons;

  /// The value of [attribute], or null for any value.
  VariationValue? valueOf(ProductAttribute attribute) {
    for (final value in values) {
      if (value.isFor(attribute)) {
        return value;
      }
    }
    return null;
  }
}

/// Marks a field [VariationFields.copyWith] keeps, where null is a value.
const Object _unchanged = Object();

/// The fields of a variation the member edits.
class VariationFields {
  const VariationFields({
    this.values = const {},
    this.priceType = PriceType.fixed,
    this.regularPrice = '',
    this.sku = '',
    this.imageId,
  });

  /// The fields of [variation] for the variation attributes [attributes].
  factory VariationFields.of(
    Variation variation,
    List<ProductAttribute> attributes,
  ) => VariationFields(
    values: {
      for (final (index, attribute) in attributes.indexed)
        index: switch (variation.valueOf(attribute)) {
          VariationValue(:final int termId) => termId,
          VariationValue(:final String option) => option,
          _ => null,
        },
    },
    priceType: variation.priceType ?? PriceType.fixed,
    regularPrice: variation.regularPrice ?? '',
    sku: variation.sku,
    imageId: variation.imageId,
  );

  /// Value chosen for each variation attribute, by its position: a term ID,
  /// an option, or null for any value.
  final Map<int, Object?> values;
  final PriceType priceType;
  final String regularPrice;
  final String sku;

  /// Image of the variation, or null for none.
  final int? imageId;

  VariationFields copyWith({
    Map<int, Object?>? values,
    PriceType? priceType,
    String? regularPrice,
    String? sku,
    Object? imageId = _unchanged,
  }) => VariationFields(
    values: values ?? this.values,
    priceType: priceType ?? this.priceType,
    regularPrice: regularPrice ?? this.regularPrice,
    sku: sku ?? this.sku,
    imageId: identical(imageId, _unchanged) ? this.imageId : imageId as int?,
  );

  List<Map<String, Object?>> _attributes(List<ProductAttribute> attributes) => [
    for (final (index, attribute) in attributes.indexed)
      switch (attribute) {
        GlobalProductAttribute(:final attributeId) => VariationValue.global(
          attributeId,
          values[index] as int?,
        ).toJson(),
        CustomProductAttribute(:final name) => VariationValue.custom(
          name,
          values[index] as String?,
        ).toJson(),
      },
  ];

  /// Body of the creation of a variation.
  Map<String, Object?> creation(List<ProductAttribute> attributes) => {
    'attributes': _attributes(attributes),
    'price_type': priceType.value,
    if (priceType == PriceType.fixed)
      'regular_price': normalizePrice(regularPrice),
    'sku': sku.trim(),
    if (imageId != null) 'image_id': imageId,
  };

  /// Body of the change from [before]: only the changed fields, the price
  /// mode with a new price.
  Map<String, Object?> changesFrom(
    VariationFields before,
    List<ProductAttribute> attributes,
  ) {
    final changes = <String, Object?>{};
    final now = _attributes(attributes);
    if (now.toString() != before._attributes(attributes).toString()) {
      changes['attributes'] = now;
    }
    final price = priceType == PriceType.fixed
        ? normalizePrice(regularPrice)
        : null;
    final pricedBefore = before.priceType == PriceType.fixed
        ? normalizePrice(before.regularPrice)
        : null;
    if (priceType != before.priceType || price != pricedBefore) {
      changes['price_type'] = priceType.value;
      if (price != null) {
        changes['regular_price'] = price;
      }
    }
    if (sku.trim() != before.sku.trim()) {
      changes['sku'] = sku.trim();
    }
    if (imageId != before.imageId) {
      changes['image_id'] = imageId;
    }
    return changes;
  }
}
