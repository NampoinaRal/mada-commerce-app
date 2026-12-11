import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/application/auth/auth_controller.dart';
import 'package:madacommerce/src/application/providers.dart';
import 'package:madacommerce/src/data/auth/auth_api.dart';
import 'package:madacommerce/src/data/auth/device.dart';
import 'package:madacommerce/src/presentation/app.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_shop.dart';

void main() {
  late FakeShop shop;

  setUp(() => shop = FakeShop());

  Future<void> launch(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
  }) async {
    tester.platformDispatcher.localesTestValue = [locale];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          httpClientProvider.overrideWithValue(shop.client),
          credentialStoreProvider.overrideWithValue(
            MemoryCredentialStore(shop.credentialsOf(shop.openSession())),
          ),
          deviceProvider.overrideWith(
            (ref) async =>
                const DeviceDescription(DeviceType.android, 'Pixel 7'),
          ),
          allowDevelopmentHostsProvider.overrideWithValue(false),
        ],
        child: const MadaCommerceApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Scrolls the screen until [finder] is built: long lists build their
  /// lower part on demand.
  Future<Finder> reveal(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find
            .byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            )
            // The list of the screen, not a text field inside it.
            .first,
      );
    }
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    return finder.last;
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final finder = await reveal(tester, find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    final field = await reveal(tester, find.widgetWithText(TextField, label));
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  testWidgets('creates a product with variations, then publishes it', (
    tester,
  ) async {
    final size = shop.addAttribute('Size', ['S', 'M', 'L'])['id'] as int;
    await launch(tester);
    await tap(tester, 'Products');
    await tap(tester, 'Add a product');

    await type(tester, 'Name', 'Akanjo');
    await tap(tester, 'With variations');
    expect(find.text('Price in ariary'), findsNothing);
    expect(
      find.text('Create the product, then add its variations.'),
      findsOneWidget,
    );

    await tap(tester, 'Add an attribute');
    await tap(tester, 'Size');
    // Used for variations by default in a product with variations.
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Used for variations'),
          )
          .value,
      isTrue,
    );
    await tap(tester, 'Done');
    expect(find.text('Choose at least one value.'), findsOneWidget);
    await tap(tester, 'S');
    await tap(tester, 'M');
    await tap(tester, 'Done');
    expect(find.text('S, M · For variations'), findsOneWidget);

    await tap(tester, 'Create');
    final product = shop.products.values.single;
    expect(product['type'], 'variable');
    expect(product['status'], 'draft');
    expect((product['attributes'] as List).single['term_ids'], [
      shop.termId(size, 'S'),
      shop.termId(size, 'M'),
    ]);

    // Publishing needs a valid variation.
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tap(tester, 'Save');
    expect(find.text('Error variation_required.'), findsOneWidget);
    expect(find.text('Save your changes first.'), findsOneWidget);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    await tap(tester, 'No variation yet');
    expect(find.text('Akanjo'), findsOneWidget);
    await tap(tester, 'Add a variation');
    await tap(tester, 'Any Size');
    await tap(tester, 'M');
    await type(tester, 'Price in ariary', '25 000');
    await tap(tester, 'Add');

    expect(find.text('Variation added.'), findsOneWidget);
    expect(find.text('Size: M'), findsOneWidget);
    expect(find.text('25 000 Ar'), findsOneWidget);

    // Created without a status, the product is published with its first
    // valid variation.
    expect(product['status'], 'publish');
    await back(tester);
    expect(find.text('1 variation'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isTrue);
  });

  testWidgets('shows invalid variations, and edits and deletes them', (
    tester,
  ) async {
    final size = shop.addAttribute('Size', ['S', 'M'])['id'] as int;
    final product = shop.addProduct(
      name: 'Akanjo',
      type: 'variable',
      status: 'draft',
    );
    final id = product['id'] as int;
    product['attributes'] = [
      {
        'attribute_id': size,
        'name': 'Size',
        'term_ids': [shop.termId(size, 'S')],
        'visible': true,
        'variation': true,
      },
    ];
    final valid = shop.addVariation(
      id,
      values: [
        {'attribute_id': size, 'term_id': shop.termId(size, 'S')},
      ],
    );
    // M is no longer a value of the product.
    shop.addVariation(
      id,
      values: [
        {'attribute_id': size, 'term_id': shop.termId(size, 'M')},
      ],
      price: null,
    );
    await launch(tester);
    await tap(tester, 'Products');
    await tap(tester, 'Akanjo');
    await tap(tester, '2 variations');

    expect(find.textContaining('Invalid'), findsOneWidget);
    expect(
      find.textContaining('A variation does not match the attributes'),
      findsOneWidget,
    );

    await tap(tester, 'Size: S');
    await tap(tester, 'On request');
    await tap(tester, 'Save');
    expect(find.text('Variation saved.'), findsOneWidget);
    expect(valid['price_type'], 'on_request');

    await tester.tap(find.byTooltip('Delete the variation Size: M'));
    await tester.pumpAndSettle();
    await tap(tester, 'Delete');
    expect(find.text('Variation deleted.'), findsOneWidget);
    expect(shop.variations, hasLength(1));
  });

  testWidgets('chooses and creates the categories of a product', (
    tester,
  ) async {
    final clothes = shop.addCategory('Vêtements')['id'] as int;
    shop.addCategory('Chemises', parent: clothes);
    final id = shop.addProduct(name: 'Lamba')['id'] as int;
    await launch(tester);
    await tap(tester, 'Products');
    await tap(tester, 'Lamba');

    await tap(tester, 'No category chosen');
    await tap(tester, 'Chemises');
    await tester.tap(find.text('New category').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Lamba');
    await tap(tester, 'Create');
    await tap(tester, 'Done');

    expect(find.text('Chemises, Lamba'), findsOneWidget);
    await tap(tester, 'Save');
    expect(shop.products[id]!['category_ids'], hasLength(2));
  });

  testWidgets('adds an attribute of this product only', (tester) async {
    final id = shop.addProduct(name: 'Lamba')['id'] as int;
    await launch(tester);
    await tap(tester, 'Products');
    await tap(tester, 'Lamba');

    await tap(tester, 'Add an attribute');
    expect(
      find.textContaining('The shop has no other attribute'),
      findsOneWidget,
    );
    await tap(tester, 'Attribute of this product only');
    // No variations for a simple product.
    expect(find.text('Used for variations'), findsNothing);
    await type(tester, 'Name', 'Matière');
    await type(tester, 'New value', 'Coton');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await type(tester, 'New value', 'Lin');
    await tap(tester, 'Done');
    expect(find.text('Coton, Lin'), findsOneWidget);

    await tap(tester, 'Save');
    expect(shop.products[id]!['attributes'], [
      {
        'name': 'Matière',
        'options': ['Coton', 'Lin'],
        'visible': true,
        'variation': false,
      },
    ]);

    await tap(tester, 'Matière');
    await tap(tester, 'Remove from the product');
    await tap(tester, 'Save');
    expect(shop.products[id]!['attributes'], isEmpty);
  });

  testWidgets('manages the categories of the shop', (tester) async {
    final clothes = shop.addCategory('Vêtements');
    shop.addProduct().addAll({
      'category_ids': [clothes['id']],
    });
    await launch(tester);
    await tap(tester, 'Categories');
    expect(find.text('1 product'), findsOneWidget);

    await tap(tester, 'Add a category');
    await type(tester, 'Name', 'Chemises');
    await tap(tester, 'None (top level)');
    await tap(tester, 'Vêtements');
    await tap(tester, 'Create');
    expect(find.text('Category created.'), findsOneWidget);
    final shirts = shop.categories.values.last;
    expect(shirts['parent'], clothes['id']);

    // The tree: the sub-category follows its parent.
    final names = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((tile) => (tile.title! as Text).data)
        .toList();
    expect(names, ['Vêtements', 'Chemises']);

    await tap(tester, 'Vêtements');
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tap(tester, 'Delete');
    expect(find.text('Error category_not_empty.'), findsOneWidget);
    expect(shop.categories, hasLength(2));

    await back(tester);
    await tap(tester, 'Chemises');
    await type(tester, 'Name', 'Akanjo');
    await tap(tester, 'Save');
    expect(find.text('Category saved.'), findsOneWidget);
    expect(shirts['name'], 'Akanjo');
  });

  testWidgets('manages the attributes of the shop and their values', (
    tester,
  ) async {
    final size = shop.addAttribute('Size', ['S'])['id'] as int;
    shop.addProduct().addAll({
      'attributes': [
        {
          'attribute_id': size,
          'term_ids': [shop.termId(size, 'S')],
          'visible': true,
          'variation': false,
        },
      ],
    });
    await launch(tester);
    await tap(tester, 'Attributes');
    await tap(tester, 'Size');

    await tap(tester, 'Add a value');
    await tester.enterText(find.byType(TextField).last, 'XL');
    await tap(tester, 'Add');
    expect(find.text('XL'), findsOneWidget);

    await tester.tap(
      await reveal(tester, find.byTooltip('Delete the value S')),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Delete');
    expect(find.text('Error term_in_use.'), findsOneWidget);

    await tester.tap(await reveal(tester, find.text('XL')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'XXL');
    await tap(tester, 'Save');
    expect(find.text('XXL'), findsOneWidget);

    await type(tester, 'Name', 'Taille');
    await tap(tester, 'A page per value');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Attribute saved.'), findsOneWidget);
    expect(shop.attributes[size]!['name'], 'Taille');
    expect(shop.attributes[size]!['has_archives'], isTrue);

    await tester.tap(find.byTooltip('Delete the attribute'));
    await tester.pumpAndSettle();
    await tap(tester, 'Delete');
    expect(find.text('Error attribute_in_use.'), findsOneWidget);
  });

  testWidgets('fits a small phone with large text, in French', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final size = shop.addAttribute('Taille', ['S'])['id'] as int;
    final product = shop.addProduct(name: 'Akanjo', type: 'variable');
    product['attributes'] = [
      {
        'attribute_id': size,
        'name': 'Taille',
        'term_ids': [shop.termId(size, 'S')],
        'visible': true,
        'variation': true,
      },
    ];
    shop.addVariation(
      product['id'] as int,
      values: [
        {'attribute_id': size, 'term_id': shop.termId(size, 'S')},
      ],
    );

    await launch(tester, locale: const Locale('fr'));
    await tap(tester, 'Produits');
    await tap(tester, 'Akanjo');
    expect(tester.takeException(), isNull);
    await tap(tester, '1 variation');
    expect(await reveal(tester, find.text('Taille : S')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
