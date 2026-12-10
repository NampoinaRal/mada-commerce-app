import '../api/api_client.dart';
import 'attribute.dart';
import 'category.dart';
import 'variation.dart';

/// Reads every page of [route]: the lists of categories, attributes and
/// values are short enough to be shown whole.
Future<List<T>> _all<T>(
  ApiClient client,
  String route,
  JsonParser<T> parse,
) async {
  final items = <T>[];
  var page = 1;
  while (true) {
    final result = await client.list(
      route,
      query: {'page': '$page', 'per_page': '100'},
      parse: parse,
    );
    items.addAll(result.items);
    if (!result.hasNextPage) {
      return items;
    }
    page++;
  }
}

/// Categories of the shop (`/categories`).
class CategoriesApi {
  const CategoriesApi(this._client);

  final ApiClient _client;

  Future<List<Category>> all() =>
      _all(_client, '/categories', Category.fromJson);

  Future<ApiResource<Category>> get(int id) =>
      _client.get('/categories/$id', parse: Category.fromJson);

  Future<Category> create({
    required String name,
    int? parent,
    String description = '',
    int? imageId,
  }) async => (await _client.post(
    '/categories',
    body: {
      'name': name.trim(),
      'parent': parent,
      'description': description,
      'image_id': ?imageId,
    },
    parse: Category.fromJson,
  )).data;

  Future<Category> update(
    int id, {
    required String etag,
    required Map<String, Object?> changes,
  }) async => (await _client.patch(
    '/categories/$id',
    etag: etag,
    body: changes,
    parse: Category.fromJson,
  )).data;

  Future<void> delete(int id, {required String etag}) =>
      _client.delete('/categories/$id', etag: etag);
}

/// Global attributes of the shop and their values (`/attributes`).
class AttributesApi {
  const AttributesApi(this._client);

  final ApiClient _client;

  Future<List<Attribute>> all() =>
      _all(_client, '/attributes', Attribute.fromJson);

  Future<ApiResource<Attribute>> get(int id) =>
      _client.get('/attributes/$id', parse: Attribute.fromJson);

  Future<Attribute> create(Map<String, Object?> fields) async =>
      (await _client.post(
        '/attributes',
        body: fields,
        parse: Attribute.fromJson,
      )).data;

  Future<Attribute> update(
    int id, {
    required String etag,
    required Map<String, Object?> changes,
  }) async => (await _client.patch(
    '/attributes/$id',
    etag: etag,
    body: changes,
    parse: Attribute.fromJson,
  )).data;

  Future<void> delete(int id, {required String etag}) =>
      _client.delete('/attributes/$id', etag: etag);

  Future<List<AttributeTerm>> terms(int attributeId) =>
      _all(_client, '/attributes/$attributeId/terms', AttributeTerm.fromJson);

  Future<ApiResource<AttributeTerm>> term(int attributeId, int id) => _client
      .get('/attributes/$attributeId/terms/$id', parse: AttributeTerm.fromJson);

  Future<AttributeTerm> createTerm(
    int attributeId, {
    required String name,
    String description = '',
  }) async => (await _client.post(
    '/attributes/$attributeId/terms',
    body: {'name': name.trim(), 'description': description},
    parse: AttributeTerm.fromJson,
  )).data;

  Future<AttributeTerm> updateTerm(
    int attributeId,
    int id, {
    required String etag,
    required Map<String, Object?> changes,
  }) async => (await _client.patch(
    '/attributes/$attributeId/terms/$id',
    etag: etag,
    body: changes,
    parse: AttributeTerm.fromJson,
  )).data;

  Future<void> deleteTerm(int attributeId, int id, {required String etag}) =>
      _client.delete('/attributes/$attributeId/terms/$id', etag: etag);
}

/// Variations of a variable product (`/products/{id}/variations`).
class VariationsApi {
  const VariationsApi(this._client);

  final ApiClient _client;

  Future<List<Variation>> all(int productId) =>
      _all(_client, '/products/$productId/variations', Variation.fromJson);

  Future<ApiResource<Variation>> get(int productId, int id) => _client.get(
    '/products/$productId/variations/$id',
    parse: Variation.fromJson,
  );

  Future<Variation> create(int productId, Map<String, Object?> body) async =>
      (await _client.post(
        '/products/$productId/variations',
        body: body,
        parse: Variation.fromJson,
      )).data;

  Future<Variation> update(
    int productId,
    int id, {
    required String etag,
    required Map<String, Object?> changes,
  }) async => (await _client.patch(
    '/products/$productId/variations/$id',
    etag: etag,
    body: changes,
    parse: Variation.fromJson,
  )).data;

  Future<void> delete(int productId, int id, {required String etag}) =>
      _client.delete('/products/$productId/variations/$id', etag: etag);
}
