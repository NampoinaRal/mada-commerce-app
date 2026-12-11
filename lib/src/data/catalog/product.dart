/// Product of the catalogue (`/products`).
library;

import 'dart:convert';

import 'attribute.dart';
import 'price.dart';

/// Type of a product. Only simple and variable products are managed by
/// MadaCommerce; others, created in WooCommerce, are [other].
enum ProductType {
  simple,
  variable,
  other;

  static ProductType parse(Object? value) => switch (value) {
    'simple' => simple,
    'variable' => variable,
    _ => other,
  };
}

/// Publication status. The API changes only `draft` and `publish`; other
/// WordPress statuses are [other].
enum ProductStatus {
  draft('draft'),
  publish('publish'),
  other('');

  const ProductStatus(this.value);

  /// Value of the API.
  final String value;

  static ProductStatus parse(Object? value) => switch (value) {
    'draft' => draft,
    'publish' => publish,
    _ => other,
  };
}

/// Price mode of a simple product or a variation.
enum PriceType {
  fixed('fixed'),
  onRequest('on_request');

  const PriceType(this.value);

  /// Value of the API.
  final String value;

  static PriceType? parse(Object? value) => switch (value) {
    'fixed' => fixed,
    'on_request' => onRequest,
    _ => null,
  };
}

/// Whether MadaCommerce can edit a product changed outside of it.
class Compatibility {
  const Compatibility({this.isCompatible = true, this.reasons = const []});

  factory Compatibility.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      return const Compatibility();
    }
    return Compatibility(
      isCompatible: json['is_compatible'] as bool? ?? true,
      reasons: [
        for (final reason in json['reasons'] as List? ?? const [])
          reason as String,
      ],
    );
  }

  final bool isCompatible;

  /// Codes of the reasons, such as `sale_price_not_supported`.
  final List<String> reasons;
}

/// A product as the API returns it.
class Product {
  const Product({
    required this.id,
    required this.type,
    required this.status,
    required this.name,
    this.permalink,
    this.description = '',
    this.shortDescription = '',
    this.sku = '',
    this.priceType,
    this.regularPrice,
    this.imageId,
    this.galleryIds = const [],
    this.categoryIds = const [],
    this.attributes = const [],
    this.variationIds = const [],
    this.dateModified,
    this.compatibility = const Compatibility(),
  });

  /// Reads a product of the API.
  ///
  /// Throws a [TypeError] or a [FormatException] for another value.
  factory Product.fromJson(Object? json) {
    final map = json as Map<String, dynamic>;
    final modified = map['date_modified'] as String?;
    final link = map['permalink'] as String?;
    return Product(
      id: map['id'] as int,
      type: ProductType.parse(map['type']),
      status: ProductStatus.parse(map['status']),
      name: map['name'] as String? ?? '',
      permalink: link == null || link.isEmpty ? null : Uri.parse(link),
      description: map['description'] as String? ?? '',
      shortDescription: map['short_description'] as String? ?? '',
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
      galleryIds: [
        for (final id in map['gallery_ids'] as List? ?? const []) id as int,
      ],
      categoryIds: [
        for (final id in map['category_ids'] as List? ?? const []) id as int,
      ],
      attributes: [
        for (final attribute in map['attributes'] as List? ?? const [])
          ProductAttribute.fromJson(attribute),
      ],
      variationIds: [
        for (final id in map['variation_ids'] as List? ?? const []) id as int,
      ],
      dateModified: modified == null ? null : DateTime.parse(modified),
      compatibility: Compatibility.fromJson(map['compatibility']),
    );
  }

  final int id;
  final ProductType type;
  final ProductStatus status;
  final String name;

  /// Page of the product on the shop.
  final Uri? permalink;
  final String description;
  final String shortDescription;
  final String sku;

  /// Price mode, null for a variable product: its variations carry prices.
  final PriceType? priceType;

  /// Fixed price in ariary, as digits, or null.
  final String? regularPrice;

  /// Main image, shown in the lists and first on the product page.
  final int? imageId;

  /// Other images of the product, in their order on the product page.
  final List<int> galleryIds;
  final List<int> categoryIds;
  final List<ProductAttribute> attributes;
  final List<int> variationIds;
  final DateTime? dateModified;
  final Compatibility compatibility;

  /// Whether the member can change it in the app: a simple or variable
  /// product that MadaCommerce can edit.
  bool get isEditable =>
      type != ProductType.other && compatibility.isCompatible;

  /// Attributes the variations are made from.
  List<ProductAttribute> get variationAttributes => [
    for (final attribute in attributes)
      if (attribute.variation) attribute,
  ];
}

/// Marks a field [ProductFields.copyWith] keeps, where null is a value.
const Object _unchanged = Object();

/// The fields of a product the member edits.
class ProductFields {
  const ProductFields({
    this.type = ProductType.simple,
    this.name = '',
    this.status = ProductStatus.publish,
    this.priceType = PriceType.fixed,
    this.regularPrice = '',
    this.sku = '',
    this.shortDescription = '',
    this.description = '',
    this.imageId,
    this.galleryIds = const [],
    this.categoryIds = const [],
    this.attributes = const [],
  });

  /// The fields of [product].
  factory ProductFields.of(Product product) => ProductFields(
    type: product.type,
    name: product.name,
    status: product.status,
    priceType: product.priceType ?? PriceType.fixed,
    regularPrice: product.regularPrice ?? '',
    sku: product.sku,
    shortDescription: product.shortDescription,
    description: product.description,
    imageId: product.imageId,
    galleryIds: product.galleryIds,
    categoryIds: product.categoryIds,
    attributes: product.attributes,
  );

  /// Simple or variable; it cannot change once the product exists.
  final ProductType type;
  final String name;
  final ProductStatus status;

  /// Price mode of a simple product. A variable product has none: its
  /// variations carry the prices.
  final PriceType priceType;

  /// Price as typed, possibly with spaces between groups.
  final String regularPrice;
  final String sku;
  final String shortDescription;
  final String description;

  /// Main image, or null for none.
  final int? imageId;

  /// Other images, in their order on the product page.
  final List<int> galleryIds;
  final List<int> categoryIds;
  final List<ProductAttribute> attributes;

  bool get isVariable => type == ProductType.variable;

  ProductFields copyWith({
    ProductType? type,
    String? name,
    ProductStatus? status,
    PriceType? priceType,
    String? regularPrice,
    String? sku,
    String? shortDescription,
    String? description,
    Object? imageId = _unchanged,
    List<int>? galleryIds,
    List<int>? categoryIds,
    List<ProductAttribute>? attributes,
  }) => ProductFields(
    type: type ?? this.type,
    name: name ?? this.name,
    status: status ?? this.status,
    priceType: priceType ?? this.priceType,
    regularPrice: regularPrice ?? this.regularPrice,
    sku: sku ?? this.sku,
    shortDescription: shortDescription ?? this.shortDescription,
    description: description ?? this.description,
    imageId: identical(imageId, _unchanged) ? this.imageId : imageId as int?,
    galleryIds: galleryIds ?? this.galleryIds,
    categoryIds: categoryIds ?? this.categoryIds,
    attributes: attributes ?? this.attributes,
  );

  Map<String, Object?> _values() => {
    'name': name.trim(),
    'status': status.value,
    if (!isVariable) ...{
      'price_type': priceType.value,
      'regular_price': priceType == PriceType.fixed
          ? normalizePrice(regularPrice)
          : null,
    },
    'sku': sku.trim(),
    'short_description': shortDescription,
    'description': description,
    'image_id': imageId,
    // The order of the gallery is that of the product page.
    'gallery_ids': galleryIds,
    'category_ids': [...categoryIds]..sort(),
    'attributes': [
      for (final attribute in attributes)
        // Only a variable product makes variations.
        isVariable
            ? attribute.toJson()
            : attribute.withFlags(variation: false).toJson(),
    ],
  };

  /// Body of the creation of a product with these fields.
  Map<String, Object?> creation() {
    final values = _values();
    if (priceType == PriceType.onRequest || isVariable) {
      values.remove('regular_price');
    }
    // A new product has no image until one is chosen.
    if (imageId == null) {
      values.remove('image_id');
    }
    if (galleryIds.isEmpty) {
      values.remove('gallery_ids');
    }
    // A new variable product has no variation yet: without a status, the shop
    // keeps it as a draft and publishes it with its first valid variation. A
    // draft chosen on purpose is sent.
    if (isVariable && status == ProductStatus.publish) {
      values.remove('status');
    }
    return {'type': isVariable ? 'variable' : 'simple', ...values};
  }

  /// Body of the partial change from [before]: only the changed fields.
  ///
  /// The price mode is sent with a new price, which the shop checks together.
  /// Lists replace the stored ones as a whole.
  Map<String, Object?> changesFrom(ProductFields before) {
    final now = _values();
    final then = before._values();
    final changes = {
      for (final MapEntry(:key, :value) in now.entries)
        if (jsonEncode(then[key]) != jsonEncode(value)) key: value,
    };
    if (priceType == PriceType.onRequest) {
      // Changing the mode to on request removes the fixed price.
      changes.remove('regular_price');
    }
    if (changes.containsKey('regular_price')) {
      changes['price_type'] = priceType.value;
    }
    return changes;
  }

  /// Whether the attributes the variations are made from differ from those
  /// of [before]: the variations follow them once saved.
  bool variationAttributesChangedFrom(ProductFields before) =>
      jsonEncode(_variationAttributes()) !=
      jsonEncode(before._variationAttributes());

  List<Object?> _variationAttributes() => [
    for (final attribute in attributes)
      if (attribute.variation) attribute.toJson(),
  ];

  @override
  bool operator ==(Object other) =>
      other is ProductFields &&
      other.type == type &&
      jsonEncode(other._values()) == jsonEncode(_values());

  @override
  int get hashCode => Object.hash(type, jsonEncode(_values()));
}
