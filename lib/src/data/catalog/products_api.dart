import '../api/api_client.dart';
import 'product.dart';

/// Order of the product list.
enum ProductOrder {
  /// Last changed first.
  modified('modified', 'desc'),

  /// By name, A to Z.
  name('name', 'asc');

  const ProductOrder(this.orderby, this.order);

  final String orderby;
  final String order;
}

/// Search and filters of the product list.
class ProductQuery {
  const ProductQuery({
    this.search = '',
    this.status,
    this.order = ProductOrder.modified,
  });

  final String search;

  /// Only drafts or only published products, or both when null.
  final ProductStatus? status;
  final ProductOrder order;

  ProductQuery copyWith({
    String? search,
    ProductStatus? Function()? status,
    ProductOrder? order,
  }) => ProductQuery(
    search: search ?? this.search,
    status: status == null ? this.status : status(),
    order: order ?? this.order,
  );

  @override
  bool operator ==(Object other) =>
      other is ProductQuery &&
      other.search == search &&
      other.status == status &&
      other.order == order;

  @override
  int get hashCode => Object.hash(search, status, order);
}

/// Products of the shop (`/products`).
class ProductsApi {
  const ProductsApi(this._client);

  final ApiClient _client;

  /// Number of products per page.
  static const perPage = 20;

  /// A page of the products matching [query].
  Future<ApiPage<Product>> list(ProductQuery query, {int page = 1}) =>
      _client.list(
        '/products',
        query: {
          'page': '$page',
          'per_page': '$perPage',
          'orderby': query.order.orderby,
          'order': query.order.order,
          if (query.search.trim().isNotEmpty) 'search': query.search.trim(),
          if (query.status != null) 'status': query.status!.value,
        },
        parse: Product.fromJson,
      );

  /// The product [id], with its ETag.
  Future<ApiResource<Product>> get(int id) =>
      _client.get('/products/$id', parse: Product.fromJson);

  /// Creates a simple product.
  Future<ApiResource<Product>> create(ProductFields fields) => _client.post(
    '/products',
    body: fields.creation(),
    parse: Product.fromJson,
  );

  /// Changes the fields in [changes] of the product [id] read with [etag].
  Future<ApiResource<Product>> update(
    int id, {
    required String etag,
    required Map<String, Object?> changes,
  }) => _client.patch(
    '/products/$id',
    etag: etag,
    body: changes,
    parse: Product.fromJson,
  );

  /// Moves the product [id] read with [etag] to the trash.
  Future<void> delete(int id, {required String etag}) =>
      _client.delete('/products/$id', etag: etag);
}
