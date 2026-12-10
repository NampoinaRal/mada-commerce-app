import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/catalog/catalog_api.dart';
import '../../data/catalog/variation.dart';
import 'product_editor_controller.dart';
import 'products_controller.dart';

final variationsApiProvider = Provider<VariationsApi>(
  (ref) => VariationsApi(ref.watch(shopClientProvider)),
);

/// The variations of the variable product [productId].
final variationsProvider = AsyncNotifierProvider.autoDispose
    .family<VariationsController, List<Variation>, int>(
      VariationsController.new,
    );

class VariationsController extends AsyncNotifier<List<Variation>> {
  VariationsController(this.productId);

  final int productId;

  VariationsApi get _api => ref.read(variationsApiProvider);

  @override
  Future<List<Variation>> build() =>
      ref.watch(variationsApiProvider).all(productId);

  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
  }

  Future<Variation> create(Map<String, Object?> body) async {
    final created = await _api.create(productId, body);
    _changed();
    return created;
  }

  Future<void> save(
    int id, {
    required String etag,
    required Map<String, Object?> changes,
  }) async {
    if (changes.isNotEmpty) {
      await _api.update(productId, id, etag: etag, changes: changes);
    }
    _changed();
  }

  /// Deletes the variation [id], with its ETag read just before. The shop
  /// refuses the last valid variation of a published product.
  Future<void> delete(int id) async {
    final current = await _api.get(productId, id);
    await _api.delete(productId, id, etag: current.etag ?? '');
    _changed();
  }

  /// The product's validity and list of variations follow its variations.
  void _changed() {
    ref.invalidateSelf();
    ref.invalidate(productListProvider);
    ref.invalidate(productEditorProvider(productId));
  }
}

/// The variation [id] of [productId] with its ETag, read when its form
/// opens.
final variationResourceProvider = FutureProvider.autoDispose
    .family<ApiResource<Variation>, (int, int)>(
      (ref, ids) => ref.watch(variationsApiProvider).get(ids.$1, ids.$2),
    );
