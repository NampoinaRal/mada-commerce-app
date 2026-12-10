import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/application/auth/auth_controller.dart';
import 'package:madacommerce/src/application/catalog/product_editor_controller.dart';
import 'package:madacommerce/src/application/catalog/taxonomies_controller.dart';
import 'package:madacommerce/src/application/catalog/variations_controller.dart';
import 'package:madacommerce/src/application/providers.dart';
import 'package:madacommerce/src/data/api/api_exception.dart';
import 'package:madacommerce/src/data/catalog/attribute.dart';
import 'package:madacommerce/src/data/catalog/product.dart';
import 'package:madacommerce/src/data/catalog/variation.dart';

import '../support/fake_shop.dart';

Matcher apiError(String code) =>
    throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

void main() {
  late FakeShop shop;

  Future<ProviderContainer> signedIn() async {
    final container = ProviderContainer(
      overrides: [
        httpClientProvider.overrideWithValue(shop.client),
        credentialStoreProvider.overrideWithValue(
          MemoryCredentialStore(shop.credentialsOf(shop.openSession())),
        ),
        allowDevelopmentHostsProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    return container;
  }

  setUp(() => shop = FakeShop());

  group('categories', () {
    test('are created, changed with their ETag, and deleted', () async {
      final c = await signedIn();
      c.listen(categoriesProvider, (_, _) {});
      final controller = c.read(categoriesProvider.notifier);

      final clothes = await controller.create(name: 'Vêtements');
      final shirts = await controller.create(
        name: 'Chemises',
        parent: clothes.id,
      );
      expect(await c.read(categoriesProvider.future), hasLength(2));

      final read = await c.read(categoryResourceProvider(shirts.id).future);
      await controller.save(
        shirts.id,
        etag: read.etag!,
        changes: {'name': 'Akanjo'},
      );
      expect(shop.categories[shirts.id]!['name'], 'Akanjo');

      // Its ETag changed: the old one is refused.
      await expectLater(
        controller.save(shirts.id, etag: read.etag!, changes: {'name': 'X'}),
        apiError('precondition_failed'),
      );

      final parent = await c.read(categoryResourceProvider(clothes.id).future);
      await expectLater(
        controller.delete(clothes.id, etag: parent.etag!),
        apiError('category_not_empty'),
      );
    });

    test('pass the errors of the name', () async {
      shop.addCategory('Sacs');
      final c = await signedIn();

      await expectLater(
        c.read(categoriesProvider.notifier).create(name: 'Sacs'),
        throwsA(
          isA<ApiException>().having((e) => e.fieldErrors.keys, 'fields', [
            'name',
          ]),
        ),
      );
    });
  });

  group('attributes', () {
    test('values are added, renamed, and deleted unless used', () async {
      final size = shop.addAttribute('Size', ['S', 'M'])['id'] as int;
      shop.addProduct(type: 'variable').addAll({
        'attributes': [
          {
            'attribute_id': size,
            'term_ids': [shop.termId(size, 'S')],
            'visible': true,
            'variation': true,
          },
        ],
      });
      final c = await signedIn();
      c.listen(attributeTermsProvider(size), (_, _) {});
      final values = c.read(attributeTermsProvider(size).notifier);

      final xl = await values.create('XL');
      await values.rename(xl.id, 'XXL');
      expect(
        (await c.read(attributeTermsProvider(size).future)).map((t) => t.name),
        ['S', 'M', 'XXL'],
      );

      await values.delete(shop.termId(size, 'M'));
      await expectLater(
        values.delete(shop.termId(size, 'S')),
        apiError('term_in_use'),
      );

      final attribute = await c.read(attributeResourceProvider(size).future);
      await expectLater(
        c.read(attributesProvider.notifier).delete(size, etag: attribute.etag!),
        apiError('attribute_in_use'),
      );
    });

    test('are created and changed', () async {
      final c = await signedIn();
      c.listen(attributesProvider, (_, _) {});
      final attributes = c.read(attributesProvider.notifier);

      final colour = await attributes.create({'name': 'Colour'});
      final read = await c.read(attributeResourceProvider(colour.id).future);
      await attributes.save(
        colour.id,
        etag: read.etag!,
        changes: {'order_by': 'name', 'has_archives': true},
      );

      final saved = await c.read(attributeResourceProvider(colour.id).future);
      expect(saved.data.orderBy, AttributeOrder.name);
      expect(saved.data.hasArchives, isTrue);
    });
  });

  group('variations', () {
    late int productId;
    late int size;
    late List<ProductAttribute> attributes;

    setUp(() {
      size = shop.addAttribute('Size', ['S', 'M'])['id'] as int;
      final product = shop.addProduct(type: 'variable', status: 'draft');
      productId = product['id'] as int;
      product['attributes'] = [
        {
          'attribute_id': size,
          'name': 'Size',
          'term_ids': [shop.termId(size, 'S'), shop.termId(size, 'M')],
          'visible': true,
          'variation': true,
        },
      ];
      attributes = [
        GlobalProductAttribute(
          attributeId: size,
          name: 'Size',
          termIds: [shop.termId(size, 'S'), shop.termId(size, 'M')],
          variation: true,
        ),
      ];
    });

    test('are added and changed, and the product follows', () async {
      final c = await signedIn();
      c.listen(variationsProvider(productId), (_, _) {});
      c.listen(productEditorProvider(productId), (_, _) {});
      expect(
        (await c.read(productEditorProvider(productId).future))
            .product
            .variationIds,
        isEmpty,
      );
      final controller = c.read(variationsProvider(productId).notifier);

      final small = await controller.create(
        VariationFields(
          values: {0: shop.termId(size, 'S')},
          regularPrice: '15 000',
        ).creation(attributes),
      );
      expect(small.isValid, isTrue);
      expect(small.regularPrice, '15000');
      expect(
        (await c.read(productEditorProvider(productId).future))
            .product
            .variationIds,
        [small.id],
      );

      final read = await c.read(
        variationResourceProvider((productId, small.id)).future,
      );
      final before = VariationFields.of(read.data, attributes);
      await controller.save(
        small.id,
        etag: read.etag!,
        changes: before
            .copyWith(priceType: PriceType.onRequest)
            .changesFrom(before, attributes),
      );
      final list = await c.read(variationsProvider(productId).future);
      expect(list.single.priceType, PriceType.onRequest);
      expect(list.single.regularPrice, isNull);
    });

    test('are read again when the attributes of the product change', () async {
      final medium = shop.addVariation(
        productId,
        values: [
          {'attribute_id': size, 'term_id': shop.termId(size, 'M')},
        ],
      );
      final c = await signedIn();
      c.listen(variationsProvider(productId), (_, _) {});
      c.listen(productEditorProvider(productId), (_, _) {});
      expect(
        (await c.read(variationsProvider(productId).future)).single.isValid,
        isTrue,
      );

      final edited = await c.read(productEditorProvider(productId).future);
      await c
          .read(productEditorProvider(productId).notifier)
          .save(
            edited.fields.copyWith(
              attributes: [
                (attributes.single as GlobalProductAttribute).withTerms([
                  shop.termId(size, 'S'),
                ]),
              ],
            ),
          );

      final variation = (await c.read(variationsProvider(productId).future))
          .single;
      expect(variation.id, medium['id']);
      expect(variation.isValid, isFalse);
    });

    test('the last valid variation of a published product stays', () async {
      final only = shop.addVariation(
        productId,
        values: [
          {'attribute_id': size, 'term_id': shop.termId(size, 'S')},
        ],
      );
      shop.products[productId]!['status'] = 'publish';
      final c = await signedIn();
      c.listen(variationsProvider(productId), (_, _) {});

      await expectLater(
        c
            .read(variationsProvider(productId).notifier)
            .delete(only['id'] as int),
        apiError('last_variation_protected'),
      );
    });
  });
}
