/// Attributes: global attributes of the shop with their values (terms), and
/// the attributes of a product.
library;

/// Order of the values of a global attribute on the shop.
enum AttributeOrder {
  custom('menu_order'),
  name('name'),
  nameNumeric('name_num'),
  creation('id');

  const AttributeOrder(this.value);

  /// Value of the API.
  final String value;

  static AttributeOrder parse(Object? value) => AttributeOrder.values
      .firstWhere((order) => order.value == value, orElse: () => custom);
}

/// A global attribute of the shop (`/attributes`), such as Size or Colour.
class Attribute {
  const Attribute({
    required this.id,
    required this.name,
    this.slug = '',
    this.type = 'select',
    this.orderBy = AttributeOrder.custom,
    this.hasArchives = false,
  });

  factory Attribute.fromJson(Object? json) {
    final map = json as Map<String, dynamic>;
    return Attribute(
      id: map['id'] as int,
      name: map['name'] as String? ?? '',
      slug: map['slug'] as String? ?? '',
      type: map['type'] as String? ?? 'select',
      orderBy: AttributeOrder.parse(map['order_by']),
      hasArchives: map['has_archives'] as bool? ?? false,
    );
  }

  final int id;
  final String name;

  /// Identifier without the `pa_` prefix.
  final String slug;
  final String type;
  final AttributeOrder orderBy;

  /// Whether the shop has a page per value.
  final bool hasArchives;
}

/// A value of a global attribute (`/attributes/{id}/terms`), such as XL.
class AttributeTerm {
  const AttributeTerm({
    required this.id,
    required this.name,
    this.slug = '',
    this.description = '',
  });

  factory AttributeTerm.fromJson(Object? json) {
    final map = json as Map<String, dynamic>;
    return AttributeTerm(
      id: map['id'] as int,
      name: map['name'] as String? ?? '',
      slug: map['slug'] as String? ?? '',
      description: map['description'] as String? ?? '',
    );
  }

  final int id;
  final String name;
  final String slug;
  final String description;
}

/// An attribute of a product: a global attribute with some of its values, or
/// a custom attribute with its own values.
sealed class ProductAttribute {
  const ProductAttribute({required this.visible, required this.variation});

  /// Reads an attribute of a product of the API.
  factory ProductAttribute.fromJson(Object? json) {
    final map = json as Map<String, dynamic>;
    final visible = map['visible'] as bool? ?? true;
    final variation = map['variation'] as bool? ?? false;
    if (map['attribute_id'] case final int id) {
      return GlobalProductAttribute(
        attributeId: id,
        name: map['name'] as String? ?? '',
        termIds: [for (final term in map['term_ids'] as List) term as int],
        visible: visible,
        variation: variation,
      );
    }
    return CustomProductAttribute(
      name: map['name'] as String? ?? '',
      options: [for (final option in map['options'] as List) option as String],
      visible: visible,
      variation: variation,
    );
  }

  /// Name shown to the member.
  String get name;

  /// Whether the values are shown on the product page.
  final bool visible;

  /// Whether the variations of the product are made from its values.
  final bool variation;

  /// Whether it has no value.
  bool get isEmpty;

  /// Body of the API.
  Map<String, Object?> toJson();

  ProductAttribute withFlags({bool? visible, bool? variation});
}

/// A global attribute of the shop, with the values the product uses.
final class GlobalProductAttribute extends ProductAttribute {
  const GlobalProductAttribute({
    required this.attributeId,
    required this.name,
    this.termIds = const [],
    super.visible = true,
    super.variation = false,
  });

  final int attributeId;
  @override
  final String name;
  final List<int> termIds;

  @override
  bool get isEmpty => termIds.isEmpty;

  @override
  Map<String, Object?> toJson() => {
    'attribute_id': attributeId,
    // The shop keeps its own order of the values.
    'term_ids': [...termIds]..sort(),
    'visible': visible,
    'variation': variation,
  };

  GlobalProductAttribute withTerms(List<int> termIds) => GlobalProductAttribute(
    attributeId: attributeId,
    name: name,
    termIds: termIds,
    visible: visible,
    variation: variation,
  );

  @override
  GlobalProductAttribute withFlags({bool? visible, bool? variation}) =>
      GlobalProductAttribute(
        attributeId: attributeId,
        name: name,
        termIds: termIds,
        visible: visible ?? this.visible,
        variation: variation ?? this.variation,
      );
}

/// An attribute of this product only, with its values as text.
final class CustomProductAttribute extends ProductAttribute {
  const CustomProductAttribute({
    required this.name,
    this.options = const [],
    super.visible = true,
    super.variation = false,
  });

  @override
  final String name;
  final List<String> options;

  @override
  bool get isEmpty => options.isEmpty;

  @override
  Map<String, Object?> toJson() => {
    'name': name.trim(),
    'options': options,
    'visible': visible,
    'variation': variation,
  };

  CustomProductAttribute withValues({String? name, List<String>? options}) =>
      CustomProductAttribute(
        name: name ?? this.name,
        options: options ?? this.options,
        visible: visible,
        variation: variation,
      );

  @override
  CustomProductAttribute withFlags({bool? visible, bool? variation}) =>
      CustomProductAttribute(
        name: name,
        options: options,
        visible: visible ?? this.visible,
        variation: variation ?? this.variation,
      );
}
