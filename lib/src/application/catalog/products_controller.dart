import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/catalog/product.dart';
import '../../data/catalog/products_api.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_state.dart';

/// API client of the shop of the signed-in member.
///
/// Follows the connection only: renewing the tokens, which updates the
/// member, does not read the catalogue again.
final shopClientProvider = Provider<ApiClient>((ref) {
  final client = ref.watch(
    authControllerProvider.select(
      (state) => switch (state.value) {
        SignedIn(:final connection) => connection.client,
        _ => null,
      },
    ),
  );
  if (client == null) {
    throw StateError('No member is signed in.');
  }
  return client;
});

/// Products of the shop of the signed-in member.
final productsApiProvider = Provider<ProductsApi>(
  (ref) => ProductsApi(ref.watch(shopClientProvider)),
);

/// Search and filters of the product list.
final productQueryProvider =
    NotifierProvider<ProductQueryController, ProductQuery>(
      ProductQueryController.new,
    );

class ProductQueryController extends Notifier<ProductQuery> {
  @override
  ProductQuery build() {
    // A new member starts with the whole list.
    ref.watch(productsApiProvider);
    return const ProductQuery();
  }

  void search(String text) => state = state.copyWith(search: text);

  void onlyStatus(ProductStatus? status) =>
      state = state.copyWith(status: () => status);

  void orderBy(ProductOrder order) => state = state.copyWith(order: order);
}

/// The products loaded so far, page after page.
class ProductList {
  const ProductList({
    required this.items,
    required this.total,
    required this.page,
    required this.hasMore,
    this.isLoadingMore = false,
    this.moreError,
  });

  final List<Product> items;

  /// Number of products matching the query.
  final int total;

  /// Last page loaded.
  final int page;
  final bool hasMore;
  final bool isLoadingMore;

  /// Why the next page could not be loaded.
  final Object? moreError;

  ProductList copyWith({
    List<Product>? items,
    int? total,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
    Object? Function()? moreError,
  }) => ProductList(
    items: items ?? this.items,
    total: total ?? this.total,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    moreError: moreError == null ? this.moreError : moreError(),
  );
}

/// The product list of the current query.
final productListProvider =
    AsyncNotifierProvider<ProductListController, ProductList>(
      ProductListController.new,
    );

class ProductListController extends AsyncNotifier<ProductList> {
  @override
  Future<ProductList> build() async {
    final query = ref.watch(productQueryProvider);
    final page = await ref.watch(productsApiProvider).list(query);
    return ProductList(
      items: page.items,
      total: page.total,
      page: 1,
      hasMore: page.hasNextPage,
    );
  }

  /// Loads the next page, once at a time.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        !current.hasMore ||
        current.isLoadingMore ||
        state.isLoading) {
      return;
    }
    state = AsyncData(
      current.copyWith(isLoadingMore: true, moreError: () => null),
    );
    final query = ref.read(productQueryProvider);
    try {
      final page = await ref
          .read(productsApiProvider)
          .list(query, page: current.page + 1);
      if (!ref.mounted || ref.read(productQueryProvider) != query) {
        return;
      }
      // A product may move between pages while the member scrolls.
      final known = {for (final product in current.items) product.id};
      state = AsyncData(
        current.copyWith(
          items: [
            ...current.items,
            ...page.items.where((product) => !known.contains(product.id)),
          ],
          total: page.total,
          page: current.page + 1,
          hasMore: page.hasNextPage,
          isLoadingMore: false,
        ),
      );
    } on Object catch (error) {
      if (ref.mounted) {
        state = AsyncData(
          current.copyWith(isLoadingMore: false, moreError: () => error),
        );
      }
    }
  }

  /// Creates a simple product, and returns it. The list is read again.
  Future<Product> create(ProductFields fields) async {
    final created = await ref.read(productsApiProvider).create(fields);
    ref.invalidateSelf();
    return created.data;
  }

  /// Reads the list again from its first page.
  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
  }
}
