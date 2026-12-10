import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/catalog/products_controller.dart';
import '../../data/api/api_exception.dart';
import '../../data/catalog/product.dart';
import '../../data/catalog/products_api.dart';
import '../error_messages.dart';
import '../media/media_image.dart';
import '../routes.dart';
import 'product_labels.dart';

/// The products of the shop, with search, filters and pages loaded as the
/// member scrolls.
class ProductListScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const ProductListScreen({super.key});

  @override
  ConsumerState<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends ConsumerState<ProductListScreen> {
  late final _search = TextEditingController(
    text: ref.read(productQueryProvider).search,
  );
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      ref.read(productQueryProvider.notifier).search(text);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final query = ref.watch(productQueryProvider);
    final list = ref.watch(productListProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.productsTitle),
        actions: [
          PopupMenuButton<ProductOrder>(
            icon: const Icon(Icons.sort),
            tooltip: l10n.productsSort,
            initialValue: query.order,
            onSelected: ref.read(productQueryProvider.notifier).orderBy,
            itemBuilder: (context) => [
              PopupMenuItem(
                value: ProductOrder.modified,
                child: Text(l10n.productsSortRecent),
              ),
              PopupMenuItem(
                value: ProductOrder.name,
                child: Text(l10n.productsSortName),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.newProduct),
        icon: const Icon(Icons.add),
        label: Text(l10n.productsAdd),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l10n.productsSearch,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              spacing: 8,
              children: [
                for (final (status, label) in [
                  (null, l10n.productsFilterAll),
                  (ProductStatus.publish, l10n.productsFilterPublished),
                  (ProductStatus.draft, l10n.productsFilterDrafts),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: query.status == status,
                    onSelected: (_) => ref
                        .read(productQueryProvider.notifier)
                        .onlyStatus(status),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 4,
            child: list.isLoading && list.hasValue
                ? const LinearProgressIndicator()
                : null,
          ),
          Expanded(
            child: switch (list) {
              AsyncError(:final error) => _Failure(error),
              AsyncValue(:final value?) => _Products(
                value,
                searching:
                    query.search.trim().isNotEmpty || query.status != null,
              ),
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
        ],
      ),
    );
  }
}

class _Products extends ConsumerWidget {
  const _Products(this.list, {required this.searching});

  final ProductList list;
  final bool searching;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(productListProvider.notifier);

    if (list.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: controller.reload,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              searching ? l10n.productsNoMatch : l10n.productsEmpty,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: controller.reload,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.extentAfter < 400) {
            controller.loadMore();
          }
          return false;
        },
        child: ListView.builder(
          // Room for the button over the end of the list.
          padding: const EdgeInsets.only(bottom: 88),
          itemCount: list.items.length + 2,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  l10n.productsCount(list.total),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              );
            }
            if (index <= list.items.length) {
              return _ProductTile(list.items[index - 1]);
            }
            return _More(list);
          },
        ),
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile(this.product);

  final Product product;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDraft = product.status != ProductStatus.publish;

    return ListTile(
      leading: MediaThumbnail(id: product.imageId, size: 48),
      title: Text(productName(l10n, product)),
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: productPriceLabel(l10n, product)),
            if (isDraft) ...[
              const TextSpan(text: ' · '),
              TextSpan(
                text: l10n.productDraft,
                style: TextStyle(color: theme.colorScheme.tertiary),
              ),
            ],
            if (!product.compatibility.isCompatible) ...[
              const TextSpan(text: ' · '),
              TextSpan(
                text: l10n.productNeedsAttention,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(Routes.product(product.id)),
    );
  }
}

/// End of the list: the next page loading, or why it could not be loaded.
class _More extends ConsumerWidget {
  const _More(this.list);

  final ProductList list;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    if (list.moreError != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(l10n.productsLoadMoreFailed, textAlign: TextAlign.center),
            TextButton(
              onPressed: ref.read(productListProvider.notifier).loadMore,
              child: Text(l10n.retry),
            ),
          ],
        ),
      );
    }
    if (list.hasMore) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return const SizedBox.shrink();
  }
}

class _Failure extends ConsumerWidget {
  const _Failure(this.error);

  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final error = this.error;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              error is ApiException
                  ? apiErrorMessage(l10n, error)
                  : l10n.errorUnknown,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: ref.read(productListProvider.notifier).reload,
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}
