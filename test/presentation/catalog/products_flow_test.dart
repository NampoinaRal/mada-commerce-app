import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/application/auth/auth_controller.dart';
import 'package:madacommerce/src/application/providers.dart';
import 'package:madacommerce/src/data/auth/auth_api.dart';
import 'package:madacommerce/src/data/auth/device.dart';
import 'package:madacommerce/src/presentation/app.dart';
import 'package:madacommerce/src/presentation/auth/sign_in_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_shop.dart';

void main() {
  late FakeShop shop;
  late List<Uri> opened;

  setUp(() {
    shop = FakeShop();
    opened = [];
  });

  /// Opens the app signed in, on the product list.
  Future<void> openProducts(
    WidgetTester tester, {
    String role = 'owner',
    Locale locale = const Locale('en'),
  }) async {
    tester.platformDispatcher.localesTestValue = [locale];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    shop.roles['hery@tsena.mg'] = role;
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
          urlOpenerProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return true;
          }),
        ],
        child: const MadaCommerceApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.text(locale.languageCode == 'fr' ? 'Produits' : 'Products'),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  /// Types [text] in the field [label], as the member would, frame by frame.
  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.enterText(field(label), text);
    await tester.pump();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  testWidgets('lists the products with their price and state', (tester) async {
    shop
      ..addProduct(name: 'Lamba mena', modified: '2026-12-03T10:00:00Z')
      ..addProduct(
        name: 'Satroka',
        status: 'draft',
        priceType: 'on_request',
        price: null,
        modified: '2026-12-02T10:00:00Z',
      )
      ..addProduct(
        name: 'Akanjo',
        type: 'variable',
        compatible: false,
        reasons: ['no_valid_variation'],
        modified: '2026-12-01T10:00:00Z',
      );

    await openProducts(tester, role: 'collaborator');

    expect(find.text('3 products'), findsOneWidget);
    expect(find.text('15 000 Ar'), findsOneWidget);
    expect(find.textContaining('Price on request · Draft'), findsOneWidget);
    expect(
      find.textContaining('Price per variation · Changed outside MadaCommerce'),
      findsOneWidget,
    );
  });

  testWidgets('searches, and tells when nothing matches', (tester) async {
    shop
      ..addProduct(name: 'Lamba mena')
      ..addProduct(name: 'Satroka', status: 'draft');
    await openProducts(tester);

    await tapText(tester, 'Drafts');
    expect(find.text('Satroka'), findsOneWidget);
    expect(find.text('Lamba mena'), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'lamba');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('No product matches this search.'), findsOneWidget);
  });

  testWidgets('invites to add the first product', (tester) async {
    await openProducts(tester);

    expect(find.textContaining('No products yet'), findsOneWidget);
  });

  testWidgets('loads more products while scrolling', (tester) async {
    for (var i = 0; i < 30; i++) {
      shop.addProduct(
        name: 'Product $i',
        modified: '2026-12-01T10:${i.toString().padLeft(2, '0')}:00Z',
      );
    }
    await openProducts(tester);

    await tester.scrollUntilVisible(
      find.text('Product 0'),
      300,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Product 0'), findsOneWidget);
  });

  testWidgets('creates a published product, checking the fields first', (
    tester,
  ) async {
    await openProducts(tester);
    await tapText(tester, 'Add a product');

    await tapText(tester, 'Create');
    expect(find.text('Give the product a name.'), findsOneWidget);
    expect(
      find.text('Enter a whole number of ariary greater than zero.'),
      findsOneWidget,
    );
    expect(shop.products, isEmpty);

    await type(tester, 'Name', 'Satroka');
    await type(tester, 'Price in ariary', '2 500');
    expect(find.text('Shown as 2 500 Ar.'), findsOneWidget);
    await tapText(tester, 'Create');

    expect(find.text('Product created.'), findsOneWidget);
    expect(find.text('Edit product'), findsOneWidget);
    final created = shop.products.values.single;
    expect(created['status'], 'publish');
    expect(created['regular_price'], '2500');

    // Back to the list, which shows the new product.
    await back(tester);
    expect(find.text('Satroka'), findsOneWidget);
  });

  testWidgets('creates a product on request, without a price field', (
    tester,
  ) async {
    await openProducts(tester);
    await tapText(tester, 'Add a product');

    await type(tester, 'Name', 'Satroka');
    await tapText(tester, 'On request');
    expect(field('Price in ariary'), findsNothing);
    await tapText(tester, 'Create');

    expect(shop.products.values.single['price_type'], 'on_request');
  });

  testWidgets('saves the changes, and publishes', (tester) async {
    final id = shop.addProduct(status: 'draft')['id'] as int;
    await openProducts(tester);
    await tapText(tester, 'Lamba mena');

    await type(tester, 'Price in ariary', '18000');
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tapText(tester, 'Save');

    expect(find.text('Product saved.'), findsOneWidget);
    expect(shop.products[id]!['regular_price'], '18000');
    expect(shop.products[id]!['status'], 'publish');

    await tester.tap(find.byType(PopupMenuButton<void Function()>));
    await tester.pumpAndSettle();
    await tapText(tester, 'View on the shop');
    expect(opened, [Uri.parse('https://tsena.mg/product/$id/')]);
  });

  testWidgets('shows the errors of the shop next to the fields', (
    tester,
  ) async {
    shop.addProduct(name: 'Satroka', sku: 'ST-1');
    shop.addProduct(name: 'Lamba mena', sku: 'LM-1');
    await openProducts(tester);
    await tapText(tester, 'Lamba mena');

    await type(tester, 'Reference (SKU)', 'ST-1');
    await tapText(tester, 'Save');

    expect(find.text('Check the fields marked in red.'), findsOneWidget);
    expect(find.text('This reference is already used.'), findsOneWidget);

    await type(tester, 'Reference (SKU)', 'LM-2');
    await tester.pumpAndSettle();
    expect(find.text('This reference is already used.'), findsNothing);
  });

  testWidgets('offers to reload a product changed elsewhere', (tester) async {
    final id = shop.addProduct()['id'] as int;
    await openProducts(tester);
    await tapText(tester, 'Lamba mena');
    shop.changeElsewhere(id, {'name': 'Lamba mena lehibe'});

    await type(tester, 'Reference (SKU)', 'LM-9');
    await tapText(tester, 'Save');
    expect(find.text('Changed on another device'), findsOneWidget);
    await tapText(tester, 'Reload');

    expect(
      find.widgetWithText(TextFormField, 'Lamba mena lehibe'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextFormField, 'LM-9'), findsNothing);
    expect(shop.products[id]!['sku'], '');
  });

  testWidgets('asks before leaving unsaved changes', (tester) async {
    shop.addProduct();
    await openProducts(tester);
    await tapText(tester, 'Lamba mena');

    // Unchanged: leaves at once.
    await back(tester);
    expect(find.text('Products'), findsOneWidget);

    await tapText(tester, 'Lamba mena');
    await type(tester, 'Name', 'Lamba');
    await back(tester);
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tapText(tester, 'Keep editing');
    expect(find.text('Edit product'), findsOneWidget);

    await back(tester);
    await tapText(tester, 'Discard');
    expect(find.text('Lamba mena'), findsOneWidget);
    expect(shop.products.values.single['name'], 'Lamba mena');
  });

  testWidgets('moves a product to the trash', (tester) async {
    final id = shop.addProduct()['id'] as int;
    await openProducts(tester);
    await tapText(tester, 'Lamba mena');
    await type(tester, 'Name', 'Unsaved');

    await tester.tap(find.byType(PopupMenuButton<void Function()>));
    await tester.pumpAndSettle();
    await tapText(tester, 'Move to the trash');
    expect(find.text('Move this product to the trash?'), findsOneWidget);
    await tapText(tester, 'Move to the trash');

    expect(shop.products[id]!['status'], 'trash');
    expect(find.text('“Lamba mena” was moved to the trash.'), findsOneWidget);
    expect(find.textContaining('No products yet'), findsOneWidget);
  });

  testWidgets('shows a product it cannot change, with the reasons', (
    tester,
  ) async {
    shop.addProduct(
      name: 'Akanjo',
      compatible: false,
      reasons: ['sale_price_not_supported'],
    );
    await openProducts(tester);
    await tapText(tester, 'Akanjo');

    expect(find.textContaining('changed outside MadaCommerce'), findsOneWidget);
    expect(find.textContaining('has a sale price'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('fits a small phone with large text, in French', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    shop.addProduct(name: 'Lamba mena tena lava sy tsara tarehy');

    await openProducts(tester, locale: const Locale('fr'));
    expect(tester.takeException(), isNull);

    await tapText(tester, 'Ajouter un produit');
    expect(find.text('Nouveau produit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
