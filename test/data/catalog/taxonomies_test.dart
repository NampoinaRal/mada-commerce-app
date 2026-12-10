import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/data/catalog/attribute.dart';
import 'package:madacommerce/src/data/catalog/category.dart';
import 'package:madacommerce/src/data/catalog/product.dart';
import 'package:madacommerce/src/data/catalog/variation.dart';

void main() {
  group('categories', () {
    const clothes = Category(id: 1, name: 'Vêtements');
    const shirts = Category(id: 2, name: 'Chemises', parent: 1);
    const linen = Category(id: 3, name: 'Lin', parent: 2);
    const bags = Category(id: 4, name: 'Sacs');
    const orphan = Category(id: 5, name: 'Ancienne', parent: 99);

    test('are ordered as a tree, by name', () {
      final tree = categoryTree([linen, bags, shirts, clothes, orphan]);

      expect(
        [for (final entry in tree) '${entry.depth}:${entry.category.name}'],
        ['0:Ancienne', '0:Sacs', '0:Vêtements', '1:Chemises', '2:Lin'],
      );
    });

    test('cannot be placed under themselves or their sub-categories', () {
      expect(categoryWithDescendants([clothes, shirts, linen, bags], 1), {
        1,
        2,
        3,
      });
    });

    test('read a top-level parent as none', () {
      expect(
        Category.fromJson({'id': 1, 'name': 'A', 'parent': 0}).parent,
        isNull,
      );
      expect(
        Category.fromJson({'id': 1, 'name': 'A', 'parent': null}).parent,
        isNull,
      );
    });
  });

  group('attributes of a product', () {
    test('read global and custom attributes', () {
      final global = ProductAttribute.fromJson({
        'attribute_id': 5,
        'name': 'Size',
        'term_ids': [18],
        'visible': true,
        'variation': true,
      });
      final custom = ProductAttribute.fromJson({
        'name': 'Matière',
        'options': ['Coton', 'Lin'],
        'visible': false,
        'variation': false,
      });

      expect(global, isA<GlobalProductAttribute>());
      expect((global as GlobalProductAttribute).termIds, [18]);
      expect(global.variation, isTrue);
      expect(custom, isA<CustomProductAttribute>());
      expect(custom.visible, isFalse);
      expect(custom.toJson(), {
        'name': 'Matière',
        'options': ['Coton', 'Lin'],
        'visible': false,
        'variation': false,
      });
    });
  });

  group('variations', () {
    const size = GlobalProductAttribute(
      attributeId: 5,
      name: 'Size',
      termIds: [18, 19],
      variation: true,
    );
    const material = CustomProductAttribute(
      name: 'Matière',
      options: ['Coton', 'Lin'],
      variation: true,
    );
    final variation = Variation.fromJson({
      'id': 40,
      'parent_id': 30,
      'attributes': [
        {'attribute_id': 5, 'term_id': 18},
        {'name': 'Matière', 'option': null},
      ],
      'sku': 'AK-S',
      'price_type': 'fixed',
      'regular_price': '15000',
      'is_valid': false,
      'reasons': ['invalid_variation_attributes'],
    });

    test('read the value of each attribute, null for any value', () {
      final fields = VariationFields.of(variation, [size, material]);

      expect(fields.values, {0: 18, 1: null});
      expect(variation.isValid, isFalse);
      expect(variation.reasons, ['invalid_variation_attributes']);
    });

    test('a new variation sends all its values and its price', () {
      expect(
        const VariationFields(
          values: {0: 19, 1: 'Lin'},
          regularPrice: '18 000',
        ).creation([size, material]),
        {
          'attributes': [
            {'attribute_id': 5, 'term_id': 19},
            {'name': 'Matière', 'option': 'Lin'},
          ],
          'price_type': 'fixed',
          'regular_price': '18000',
          'sku': '',
        },
      );
    });

    test('a change sends only what changed', () {
      final before = VariationFields.of(variation, [size, material]);

      expect(
        before.copyWith(sku: 'AK-M').changesFrom(before, [size, material]),
        {'sku': 'AK-M'},
      );
      expect(
        before.copyWith(priceType: PriceType.onRequest).changesFrom(before, [
          size,
          material,
        ]),
        {'price_type': 'on_request'},
      );
      expect(
        before.copyWith(values: {0: 19, 1: null}).changesFrom(before, [
          size,
          material,
        ]),
        {
          'attributes': [
            {'attribute_id': 5, 'term_id': 19},
            {'name': 'Matière', 'option': null},
          ],
        },
      );
    });
  });
}
