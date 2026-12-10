import 'package:flutter_test/flutter_test.dart';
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

  test('edits only simple products that MadaCommerce manages', () {
    expect(read(shop.addProduct(type: 'variable')).isEditable, isFalse);
    expect(read(shop.addProduct(type: 'grouped')).type, ProductType.other);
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
          'status': 'draft',
          'price_type': 'fixed',
          'regular_price': '2500',
          'sku': '',
          'short_description': '',
          'description': '',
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
  });
}
