import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/data/catalog/attribute.dart';
import 'package:madacommerce/src/data/catalog/product.dart';

import '../../support/fake_shop.dart';

void main() {
  final shop = FakeShop();

  Product read(Map<String, dynamic> json) => Product.fromJson(json);

  test('reads a product of the API', () {
    final product = read(shop.addProduct(sku: 'LM-1', status: 'draft'));

    expect(product.type, ProductType.simple);
    expect(product.status, ProductStatus.draft);
    expect(product.priceType, PriceType.fixed);
    expect(product.regularPrice, '15000');
    expect(product.sku, 'LM-1');
    expect(
      product.permalink,
      Uri.parse('https://tsena.mg/product/${product.id}/'),
    );
    expect(product.dateModified, DateTime.utc(2026, 12, 1, 10));
    expect(product.isEditable, isTrue);
  });

  test('edits simple and variable products that MadaCommerce manages', () {
    expect(read(shop.addProduct(type: 'variable')).isEditable, isTrue);
    final grouped = read(shop.addProduct(type: 'grouped'));
    expect(grouped.type, ProductType.other);
    expect(grouped.isEditable, isFalse);
    final changed = read(
      shop.addProduct(compatible: false, reasons: ['sale_price_not_supported']),
    );
    expect(changed.isEditable, isFalse);
    expect(changed.compatibility.reasons, ['sale_price_not_supported']);
  });

  group('fields', () {
    const stored = ProductFields(
      name: 'Lamba mena',
      status: ProductStatus.publish,
      regularPrice: '15000',
      sku: 'LM-1',
    );

    test('a new product sends its type, and no price when on request', () {
      expect(
        const ProductFields(
          name: ' Satroka ',
          regularPrice: '2 500',
        ).creation(),
        {
          'type': 'simple',
          'name': 'Satroka',
          'status': 'publish',
          'price_type': 'fixed',
          'regular_price': '2500',
          'sku': '',
          'short_description': '',
          'description': '',
          'category_ids': <int>[],
          'attributes': <Object>[],
        },
      );
      expect(
        const ProductFields(
          name: 'Satroka',
          priceType: PriceType.onRequest,
          regularPrice: '2500',
        ).creation(),
        isNot(contains('regular_price')),
      );
    });

    test('a new variable product lets the shop publish it with its first '
        'valid variation', () {
      const variable = ProductFields(
        name: 'Akanjo',
        type: ProductType.variable,
      );

      expect(variable.creation(), isNot(contains('status')));
      expect(
        variable.copyWith(status: ProductStatus.draft).creation()['status'],
        'draft',
      );
    });

    test('a change sends only the changed fields', () {
      expect(stored.copyWith(sku: 'LM-2').changesFrom(stored), {'sku': 'LM-2'});
      expect(
        stored.copyWith(regularPrice: '15 000').changesFrom(stored),
        isEmpty,
      );
      expect(stored.copyWith(regularPrice: '15 000'), stored);
    });

    test('a new price is sent with its mode', () {
      expect(stored.copyWith(regularPrice: '18 000').changesFrom(stored), {
        'regular_price': '18000',
        'price_type': 'fixed',
      });
    });

    test('price on request sends only the mode', () {
      expect(
        stored.copyWith(priceType: PriceType.onRequest).changesFrom(stored),
        {'price_type': 'on_request'},
      );
      // The typed price no longer matters.
      expect(
        stored.copyWith(priceType: PriceType.onRequest, regularPrice: '1'),
        stored.copyWith(priceType: PriceType.onRequest),
      );
    });

    test('a variable product sends no price, and its attribute choices', () {
      const size = GlobalProductAttribute(
        attributeId: 5,
        name: 'Size',
        termIds: [18, 19],
        variation: true,
      );
      final body = const ProductFields(
        type: ProductType.variable,
        name: 'Akanjo',
        regularPrice: '100',
        attributes: [size],
      ).creation();

      expect(body['type'], 'variable');
      expect(body, isNot(contains('price_type')));
      expect(body, isNot(contains('regular_price')));
      expect(body['attributes'], [
        {
          'attribute_id': 5,
          'term_ids': [18, 19],
          'visible': true,
          'variation': true,
        },
      ]);
    });

    test('a simple product never makes variations', () {
      final body = const ProductFields(
        name: 'Lamba',
        regularPrice: '100',
        attributes: [
          CustomProductAttribute(
            name: 'Matière',
            options: ['Coton'],
            variation: true,
          ),
        ],
      ).creation();

      expect(
        (body['attributes'] as List).single,
        containsPair('variation', false),
      );
    });

    test('lists are sent whole when they change, whatever the order', () {
      final before = stored.copyWith(categoryIds: [3, 1]);

      expect(before.copyWith(categoryIds: [1, 3]).changesFrom(before), isEmpty);
      expect(before.copyWith(categoryIds: []).changesFrom(before), {
        'category_ids': <int>[],
      });
    });

    test('tells when the attributes of the variations change', () {
      const size = GlobalProductAttribute(
        attributeId: 5,
        name: 'Size',
        termIds: [18],
        variation: true,
      );
      final before = stored.copyWith(
        type: ProductType.variable,
        attributes: [size],
      );

      expect(
        before
            .copyWith(
              attributes: [
                size.withTerms([18, 19]),
              ],
            )
            .variationAttributesChangedFrom(before),
        isTrue,
      );
      expect(
        before
            .copyWith(
              attributes: [
                size,
                const CustomProductAttribute(
                  name: 'Matière',
                  options: ['Coton'],
                ),
              ],
            )
            .variationAttributesChangedFrom(before),
        isFalse,
      );
    });
  });
}
