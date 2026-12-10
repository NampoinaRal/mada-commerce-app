/// Product of the catalogue (`/products`).
library;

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
    this.categoryIds = const [],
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
      categoryIds: [
        for (final id in map['category_ids'] as List? ?? const []) id as int,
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
  final int? imageId;
  final List<int> categoryIds;
  final List<int> variationIds;
  final DateTime? dateModified;
  final Compatibility compatibility;

  /// Whether the member can change it in the app: a simple product that
  /// MadaCommerce can edit. Variable products come with their variations.
  bool get isEditable =>
      type == ProductType.simple && compatibility.isCompatible;
}

/// The fields of a simple product the member edits.
class ProductFields {
  const ProductFields({
    this.name = '',
    this.status = ProductStatus.draft,
    this.priceType = PriceType.fixed,
    this.regularPrice = '',
    this.sku = '',
    this.shortDescription = '',
    this.description = '',
  });

  /// The fields of [product].
  factory ProductFields.of(Product product) => ProductFields(
    name: product.name,
    status: product.status,
    priceType: product.priceType ?? PriceType.fixed,
    regularPrice: product.regularPrice ?? '',
    sku: product.sku,
    shortDescription: product.shortDescription,
    description: product.description,
  );

  final String name;
  final ProductStatus status;
  final PriceType priceType;

  /// Price as typed, possibly with spaces between groups.
  final String regularPrice;
  final String sku;
  final String shortDescription;
  final String description;

  ProductFields copyWith({
    String? name,
    ProductStatus? status,
    PriceType? priceType,
    String? regularPrice,
    String? sku,
    String? shortDescription,
    String? description,
  }) => ProductFields(
    name: name ?? this.name,
    status: status ?? this.status,
    priceType: priceType ?? this.priceType,
    regularPrice: regularPrice ?? this.regularPrice,
    sku: sku ?? this.sku,
    shortDescription: shortDescription ?? this.shortDescription,
    description: description ?? this.description,
  );

  Map<String, Object?> _values() => {
    'name': name.trim(),
    'status': status.value,
    'price_type': priceType.value,
    'regular_price': priceType == PriceType.fixed
        ? normalizePrice(regularPrice)
        : null,
    'sku': sku.trim(),
    'short_description': shortDescription,
    'description': description,
  };

  /// Body of the creation of a simple product with these fields.
  Map<String, Object?> creation() {
    final values = _values();
    if (priceType == PriceType.onRequest) {
      values.remove('regular_price');
    }
    return {'type': 'simple', ...values};
  }

  /// Body of the partial change from [before]: only the changed fields.
  ///
  /// The price mode is sent with a new price, which the shop checks together.
  Map<String, Object?> changesFrom(ProductFields before) {
    final now = _values();
    final then = before._values();
    final changes = {
      for (final MapEntry(:key, :value) in now.entries)
        if (then[key] != value) key: value,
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

  @override
  bool operator ==(Object other) =>
      other is ProductFields && _sameMap(other._values(), _values());

  @override
  int get hashCode => Object.hashAll(_values().values);

  static bool _sameMap(Map<String, Object?> a, Map<String, Object?> b) =>
      a.length == b.length && a.keys.every((key) => a[key] == b[key]);
}
