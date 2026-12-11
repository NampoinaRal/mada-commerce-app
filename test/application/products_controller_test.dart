import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/application/auth/auth_controller.dart';
import 'package:madacommerce/src/application/catalog/product_editor_controller.dart';
import 'package:madacommerce/src/application/catalog/products_controller.dart';
import 'package:madacommerce/src/application/providers.dart';
import 'package:madacommerce/src/data/api/api_exception.dart';
import 'package:madacommerce/src/data/catalog/product.dart';
import 'package:madacommerce/src/data/catalog/products_api.dart';

import '../support/fake_shop.dart';

void main() {
  late FakeShop shop;
  late FakeSession session;

  Future<ProviderContainer> signedIn() async {
    session = shop.openSession();
    final container = ProviderContainer(
      overrides: [
        httpClientProvider.overrideWithValue(shop.client),
        credentialStoreProvider.overrideWithValue(
          MemoryCredentialStore(shop.credentialsOf(session)),
        ),
        allowDevelopmentHostsProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    return container;
  }

  setUp(() => shop = FakeShop());

  group('list', () {
    test('loads the next pages as asked, once at a time', () async {
      for (var i = 0; i < 45; i++) {
        shop.addProduct(
          name: 'Product $i',
          modified: '2026-12-01T10:${i.toString().padLeft(2, '0')}:00Z',
        );
      }
      final c = await signedIn();
      c.listen(productListProvider, (_, _) {});

      final first = await c.read(productListProvider.future);
      expect(first.items, hasLength(ProductsApi.perPage));
      expect(first.items.first.name, 'Product 44');
      expect(first.total, 45);
      expect(first.hasMore, isTrue);

      final controller = c.read(productListProvider.notifier);
      await Future.wait([controller.loadMore(), controller.loadMore()]);
      await controller.loadMore();

      final all = c.read(productListProvider).value!;
      expect(all.items, hasLength(45));
      expect(all.items.map((p) => p.id).toSet(), hasLength(45));
      expect(all.hasMore, isFalse);
      expect(
        shop.requests.where(
          (r) => r == 'GET /wp-json/madacommerce/v1/products',
        ),
        hasLength(3),
      );
    });

    test('keeps the loaded products when the next page fails', () async {
      for (var i = 0; i < 25; i++) {
        shop.addProduct(name: 'Product $i');
      }
      final c = await signedIn();
      c.listen(productListProvider, (_, _) {});
      await c.read(productListProvider.future);

      shop.offline = true;
      await c.read(productListProvider.notifier).loadMore();
      final failed = c.read(productListProvider).value!;
      expect(failed.items, hasLength(20));
      expect(failed.moreError, isA<ApiException>());

      shop.offline = false;
      await c.read(productListProvider.notifier).loadMore();
      expect(c.read(productListProvider).value!.items, hasLength(25));
    });

    test('searches and filters on the shop', () async {
      shop
        ..addProduct(name: 'Lamba mena', sku: 'LM-1')
        ..addProduct(name: 'Satroka', status: 'draft')
        ..addProduct(name: 'Lamba fotsy', status: 'draft');
      final c = await signedIn();
      c.listen(productListProvider, (_, _) {});
      final query = c.read(productQueryProvider.notifier);

      query.search('lamba');
      expect((await c.read(productListProvider.future)).items, hasLength(2));

      query.onlyStatus(ProductStatus.draft);
      final drafts = await c.read(productListProvider.future);
      expect(drafts.items.single.name, 'Lamba fotsy');

      query
        ..search('')
        ..onlyStatus(null)
        ..orderBy(ProductOrder.name);
      final byName = await c.read(productListProvider.future);
      expect(byName.items.map((p) => p.name), [
        'Lamba fotsy',
        'Lamba mena',
        'Satroka',
      ]);
    });

    test('is not read again when the tokens are renewed', () async {
      shop.addProduct();
      final c = await signedIn();
      c.listen(productListProvider, (_, _) {});
      await c.read(productListProvider.future);
      final reads = shop.requests.length;

      session.accessExpired = true;
      await c.read(apiClientProvider).get('/users/me', parse: (json) => json);
      await Future<void>.delayed(Duration.zero);

      expect(
        shop.requests.skip(reads).where((r) => r.contains('/products')),
        isEmpty,
      );
      expect(c.read(productListProvider).isLoading, isFalse);
    });

    test('creates a simple product, and lists it', () async {
      final c = await signedIn();
      c.listen(productListProvider, (_, _) {});
      await c.read(productListProvider.future);

      final created = await c
          .read(productListProvider.notifier)
          .create(
            const ProductFields(
              name: 'Satroka',
              priceType: PriceType.onRequest,
            ),
          );

      expect(created.status, ProductStatus.publish);
      expect(created.priceType, PriceType.onRequest);
      expect(
        (await c.read(productListProvider.future)).items.single.name,
        'Satroka',
      );
    });
  });

  group('editor', () {
    test('sends the changes with the ETag, and keeps the new one', () async {
      final id = shop.addProduct(sku: 'LM-1')['id'] as int;
      final c = await signedIn();
      c.listen(productEditorProvider(id), (_, _) {});
      final edited = await c.read(productEditorProvider(id).future);

      await c
          .read(productEditorProvider(id).notifier)
          .save(edited.fields.copyWith(regularPrice: '18 000'));
      final saved = c.read(productEditorProvider(id)).value!;
      expect(saved.product.regularPrice, '18000');
      expect(saved.etag, '"$id-2"');

      // Saved again with the new ETag.
      await c
          .read(productEditorProvider(id).notifier)
          .save(saved.fields.copyWith(sku: 'LM-2'));
      expect(shop.products[id]!['sku'], 'LM-2');
    });

    test('tells a change made elsewhere, then reads it', () async {
      final id = shop.addProduct()['id'] as int;
      final c = await signedIn();
      c.listen(productEditorProvider(id), (_, _) {});
      final edited = await c.read(productEditorProvider(id).future);
      shop.changeElsewhere(id, {'name': 'Lamba mena lehibe'});

      await expectLater(
        c
            .read(productEditorProvider(id).notifier)
            .save(edited.fields.copyWith(sku: 'X')),
        throwsA(
          isA<ApiException>().having((e) => e.isConflict, 'conflict', isTrue),
        ),
      );
      expect(shop.products[id]!['sku'], '');

      await c.read(productEditorProvider(id).notifier).reload();
      expect(
        c.read(productEditorProvider(id)).value!.product.name,
        'Lamba mena lehibe',
      );
    });

    test('passes the errors of the fields', () async {
      shop.addProduct(sku: 'LM-1');
      final id = shop.addProduct(sku: 'LM-2')['id'] as int;
      final c = await signedIn();
      c.listen(productEditorProvider(id), (_, _) {});
      final edited = await c.read(productEditorProvider(id).future);

      await expectLater(
        c
            .read(productEditorProvider(id).notifier)
            .save(edited.fields.copyWith(sku: 'LM-1')),
        throwsA(
          isA<ApiException>().having((e) => e.fieldErrors.keys, 'fields', [
            'sku',
          ]),
        ),
      );
    });

    test('moves the product to the trash, and out of the list', () async {
      final id = shop.addProduct()['id'] as int;
      final c = await signedIn();
      c.listen(productListProvider, (_, _) {});
      c.listen(productEditorProvider(id), (_, _) {});
      expect((await c.read(productListProvider.future)).items, hasLength(1));
      await c.read(productEditorProvider(id).future);

      await c.read(productEditorProvider(id).notifier).delete();

      expect(shop.products[id]!['status'], 'trash');
      expect((await c.read(productListProvider.future)).items, isEmpty);
    });
  });
}
