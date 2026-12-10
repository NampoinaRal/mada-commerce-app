import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalog/product.dart';
import 'products_controller.dart';
import 'variations_controller.dart';

/// A product being edited: as the shop last returned it, with its ETag.
class EditedProduct {
  const EditedProduct(this.product, this.etag);

  final Product product;
  final String etag;

  /// Fields as stored: the starting point of the form.
  ProductFields get fields => ProductFields.of(product);
}

/// The product [id] in the editor.
final productEditorProvider = AsyncNotifierProvider.autoDispose
    .family<ProductEditorController, EditedProduct, int>(
      ProductEditorController.new,
    );

/// Reads, changes and deletes one product.
class ProductEditorController extends AsyncNotifier<EditedProduct> {
  ProductEditorController(this.id);

  final int id;

  @override
  Future<EditedProduct> build() async {
    final resource = await ref.watch(productsApiProvider).get(id);
    return EditedProduct(resource.data, resource.etag ?? '');
  }

  /// Sends the fields changed from the stored ones.
  ///
  /// Throws an [ApiException] when the shop refuses them; a `412` tells that
  /// the product changed elsewhere since it was read.
  Future<void> save(ProductFields fields) async {
    final current = state.requireValue;
    final changes = fields.changesFrom(current.fields);
    if (changes.isEmpty) {
      return;
    }
    final saved = await ref
        .read(productsApiProvider)
        .update(id, etag: current.etag, changes: changes);
    ref
      ..invalidate(productListProvider)
      // Whether each variation is valid follows the product's attributes.
      ..invalidate(variationsProvider(id));
    if (ref.mounted) {
      state = AsyncData(EditedProduct(saved.data, saved.etag ?? ''));
    }
  }

  /// Moves the product to the trash.
  Future<void> delete() async {
    await ref
        .read(productsApiProvider)
        .delete(id, etag: state.requireValue.etag);
    ref.invalidate(productListProvider);
  }

  /// Reads the product again, as stored on the shop.
  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
  }
}
