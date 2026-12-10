import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/catalog/attribute.dart';
import '../../data/catalog/catalog_api.dart';
import '../../data/catalog/category.dart';
import 'products_controller.dart';

final categoriesApiProvider = Provider<CategoriesApi>(
  (ref) => CategoriesApi(ref.watch(shopClientProvider)),
);

final attributesApiProvider = Provider<AttributesApi>(
  (ref) => AttributesApi(ref.watch(shopClientProvider)),
);

/// Every category of the shop.
final categoriesProvider =
    AsyncNotifierProvider<CategoriesController, List<Category>>(
      CategoriesController.new,
    );

class CategoriesController extends AsyncNotifier<List<Category>> {
  @override
  Future<List<Category>> build() => ref.watch(categoriesApiProvider).all();

  CategoriesApi get _api => ref.read(categoriesApiProvider);

  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
  }

  Future<Category> create({
    required String name,
    int? parent,
    String description = '',
    int? imageId,
  }) async {
    final created = await _api.create(
      name: name,
      parent: parent,
      description: description,
      imageId: imageId,
    );
    ref.invalidateSelf();
    // Product counts change with the products, not here.
    return created;
  }

  /// Changes the category read with [etag].
  Future<void> save(
    int id, {
    required String etag,
    required Map<String, Object?> changes,
  }) async {
    if (changes.isNotEmpty) {
      await _api.update(id, etag: etag, changes: changes);
    }
    ref.invalidateSelf();
  }

  /// Deletes the category read with [etag]. The shop refuses a category
  /// that still has products or sub-categories, and the default one.
  Future<void> delete(int id, {required String etag}) async {
    await _api.delete(id, etag: etag);
    ref.invalidateSelf();
  }
}

/// The category [id] with its ETag, read when its form opens.
final categoryResourceProvider = FutureProvider.autoDispose
    .family<ApiResource<Category>, int>(
      (ref, id) => ref.watch(categoriesApiProvider).get(id),
    );

/// Every global attribute of the shop.
final attributesProvider =
    AsyncNotifierProvider<AttributesController, List<Attribute>>(
      AttributesController.new,
    );

class AttributesController extends AsyncNotifier<List<Attribute>> {
  @override
  Future<List<Attribute>> build() => ref.watch(attributesApiProvider).all();

  AttributesApi get _api => ref.read(attributesApiProvider);

  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
  }

  Future<Attribute> create(Map<String, Object?> fields) async {
    final created = await _api.create(fields);
    ref.invalidateSelf();
    return created;
  }

  Future<void> save(
    int id, {
    required String etag,
    required Map<String, Object?> changes,
  }) async {
    if (changes.isNotEmpty) {
      await _api.update(id, etag: etag, changes: changes);
    }
    ref.invalidateSelf();
    ref.invalidate(attributeResourceProvider(id));
  }

  /// Deletes the attribute read with [etag]; the shop refuses one in use.
  Future<void> delete(int id, {required String etag}) async {
    await _api.delete(id, etag: etag);
    ref.invalidateSelf();
  }
}

/// The attribute [id] with its ETag.
final attributeResourceProvider = FutureProvider.autoDispose
    .family<ApiResource<Attribute>, int>(
      (ref, id) => ref.watch(attributesApiProvider).get(id),
    );

/// The values of the global attribute [attributeId].
final attributeTermsProvider =
    AsyncNotifierProvider.family<
      AttributeTermsController,
      List<AttributeTerm>,
      int
    >(AttributeTermsController.new);

class AttributeTermsController extends AsyncNotifier<List<AttributeTerm>> {
  AttributeTermsController(this.attributeId);

  final int attributeId;

  AttributesApi get _api => ref.read(attributesApiProvider);

  @override
  Future<List<AttributeTerm>> build() =>
      ref.watch(attributesApiProvider).terms(attributeId);

  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
  }

  Future<AttributeTerm> create(String name) async {
    final created = await _api.createTerm(attributeId, name: name);
    ref.invalidateSelf();
    return created;
  }

  /// Renames the value [id], with its ETag read just before.
  Future<void> rename(int id, String name) async {
    final current = await _api.term(attributeId, id);
    await _api.updateTerm(
      attributeId,
      id,
      etag: current.etag ?? '',
      changes: {'name': name.trim()},
    );
    ref.invalidateSelf();
  }

  /// Deletes the value [id], with its ETag read just before. The shop
  /// refuses a value in use.
  Future<void> delete(int id) async {
    final current = await _api.term(attributeId, id);
    await _api.deleteTerm(attributeId, id, etag: current.etag ?? '');
    ref.invalidateSelf();
  }
}
