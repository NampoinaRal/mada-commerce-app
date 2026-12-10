import 'dart:typed_data';

import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/application/auth/auth_controller.dart';
import 'package:madacommerce/src/application/catalog/media_controller.dart';
import 'package:madacommerce/src/application/providers.dart';
import 'package:madacommerce/src/data/auth/auth_api.dart';
import 'package:madacommerce/src/data/auth/device.dart';
import 'package:madacommerce/src/data/catalog/photo_picker.dart';
import 'package:madacommerce/src/presentation/app.dart';
import 'package:madacommerce/src/presentation/media/media_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_shop.dart';

/// A PNG of one transparent pixel, shown in place of the shop's images.
final pixel = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// The camera and the photos of a phone, answering what the test says.
class FakePicker implements PhotoPicker {
  /// The next photos given, in order; null when the member gives up.
  final next = <PickedPhoto?>[];
  final sources = <PhotoSource>[];
  bool fails = false;

  @override
  Future<PickedPhoto?> pick(PhotoSource source) async {
    sources.add(source);
    if (fails) {
      throw PlatformException(code: 'camera_access_denied');
    }
    return next.isEmpty
        ? PickedPhoto(bytes: pixel, name: 'photo.png')
        : next.removeAt(0);
  }
}

void main() {
  late FakeShop shop;
  late FakePicker picker;

  setUp(() {
    shop = FakeShop();
    picker = FakePicker();
  });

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
          photoPickerProvider.overrideWithValue(picker),
          imageLoaderProvider.overrideWithValue((_) => MemoryImage(pixel)),
        ],
        child: const MadaCommerceApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Scrolls the screen, down then up, until [finder] is built.
  Future<Finder> reveal(WidgetTester tester, Finder finder) async {
    final screen = find
        .byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        )
        .first;
    for (final delta in [200.0, -200.0]) {
      if (finder.evaluate().isNotEmpty) {
        break;
      }
      try {
        await tester.scrollUntilVisible(
          finder,
          delta,
          scrollable: screen,
          maxScrolls: 30,
        );
      } on StateError {
        // Not in this direction.
      }
    }
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    return finder.last;
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(await reveal(tester, find.text(text)));
    await tester.pumpAndSettle();
  }

  Future<void> tapTooltip(WidgetTester tester, String tooltip) async {
    await tester.tap(await reveal(tester, find.byTooltip(tooltip)));
    await tester.pumpAndSettle();
  }

  int mediaRequests() =>
      shop.requests.where((r) => r.endsWith('/media')).length;

  testWidgets('gives a product a main image and a gallery', (tester) async {
    final product = shop.addProduct(name: 'Lamba')['id'] as int;
    final older = shop.addMedia(name: 'older.jpg')['id'] as int;
    await launch(tester);
    await tap(tester, 'Products');
    await tap(tester, 'Lamba');

    // The main image, taken with the camera.
    await tap(tester, 'Main image');
    await tap(tester, 'Take a photo');
    expect(picker.sources, [PhotoSource.camera]);
    expect(find.text('Image added to the shop.'), findsOneWidget);
    expect(find.text('Tap to change it'), findsOneWidget);
    final photo = shop.uploads.single;
    expect(photo.filename, 'photo.png');

    // Two gallery photos: one from the phone, one already on the shop.
    await tapTooltip(tester, 'Add a photo to the gallery');
    await tap(tester, 'Choose from the phone');
    expect(picker.sources.last, PhotoSource.gallery);
    await tapTooltip(tester, 'Add a photo to the gallery');
    await tap(tester, "Choose among the shop's images");
    expect(find.text('Choose an image'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Image 3'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove photo 2 from the gallery'), findsOneWidget);

    await tap(tester, 'Save');
    expect(find.text('Product saved.'), findsOneWidget);
    final stored = shop.products[product]!;
    final uploaded = shop.media.keys.where((id) => id != older).toList()
      ..sort();
    expect(stored['image_id'], uploaded.first);
    expect(stored['gallery_ids'], [uploaded.last, older]);

    // Removing images.
    await tapTooltip(tester, 'Remove photo 1 from the gallery');
    await tapTooltip(tester, 'Remove the image');
    expect(find.text('No image'), findsOneWidget);
    await tap(tester, 'Save');
    expect(shop.products[product]!['image_id'], isNull);
    expect(shop.products[product]!['gallery_ids'], [older]);
  });

  testWidgets('moves a gallery photo with a long press', (tester) async {
    final product = shop.addProduct(name: 'Lamba');
    final first = shop.addMedia(name: 'first.jpg')['id'] as int;
    final second = shop.addMedia(name: 'second.jpg')['id'] as int;
    product['gallery_ids'] = [first, second];
    await launch(tester);
    await tap(tester, 'Products');
    await tap(tester, 'Lamba');

    final photo = await reveal(
      tester,
      find.byWidgetPredicate((w) => w is MediaThumbnail && w.id == first),
    );
    final gesture = await tester.startGesture(tester.getCenter(photo));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    // Past the next photo, step by step as a finger moves.
    for (var step = 0; step < 6; step++) {
      await gesture.moveBy(const Offset(25, 0));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    await tap(tester, 'Save');
    expect(shop.products[product['id']]!['gallery_ids'], [second, first]);
  });

  testWidgets('lists the products with their images, read at once', (
    tester,
  ) async {
    for (final name in ['Lamba', 'Satroka', 'Kiraro']) {
      shop.addProduct(name: name)['image_id'] = shop.addMedia()['id'];
    }
    shop.addProduct(name: 'Sobika');
    await launch(tester);
    shop.requests.clear();

    await tap(tester, 'Products');

    expect(mediaRequests(), 1);
    expect(
      find.descendant(
        of: find.byType(MediaThumbnail),
        matching: find.byType(Image),
      ),
      findsNWidgets(3),
    );
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
  });

  testWidgets('explains a photo the shop refuses, or a camera that fails', (
    tester,
  ) async {
    shop.addProduct(name: 'Lamba');
    await launch(tester);
    await tap(tester, 'Products');
    await tap(tester, 'Lamba');

    picker.next.add(const PickedPhoto(bytes: [1, 2, 3], name: 'notes.txt'));
    await tap(tester, 'Main image');
    await tap(tester, 'Choose from the phone');
    expect(
      find.text('Only JPEG, PNG and WebP images are accepted.'),
      findsOneWidget,
    );
    expect(find.text('No image'), findsOneWidget);

    shop.maxMediaSize = 10;
    await tap(tester, 'Main image');
    await tap(tester, 'Choose from the phone');
    expect(find.text('This image is too large for the shop.'), findsOneWidget);

    picker.fails = true;
    await tap(tester, 'Main image');
    await tap(tester, 'Take a photo');
    expect(find.text('The camera could not be opened.'), findsOneWidget);

    // Giving up changes nothing.
    picker
      ..fails = false
      ..next.add(null);
    await tap(tester, 'Main image');
    await tap(tester, 'Choose from the phone');
    expect(find.text('No image'), findsOneWidget);
  });

  testWidgets('manages the images of the shop', (tester) async {
    final used = shop.addMedia(name: 'used.jpg', alt: 'Lamba mena')['id'];
    shop.addMedia(name: 'free.jpg');
    shop.addProduct(name: 'Lamba')['image_id'] = used;
    await launch(tester);
    await tap(tester, 'Images');
    expect(
      find.text(
        'The images sent from MadaCommerce, and those your products use.',
      ),
      findsOneWidget,
    );

    // The newest first: the free image.
    await tester.tap(find.bySemanticsLabel('Image 1'));
    await tester.pumpAndSettle();
    expect(find.text('1200 × 900 pixels'), findsOneWidget);
    await tapTooltip(tester, 'Delete the image');
    await tap(tester, 'Delete');
    expect(find.text('Image deleted.'), findsOneWidget);
    expect(shop.media.keys, [used]);

    await tester.tap(find.bySemanticsLabel('Lamba mena'));
    await tester.pumpAndSettle();
    await tapTooltip(tester, 'Delete the image');
    await tap(tester, 'Delete');
    expect(
      find.text(
        'This image is still used on the site. Remove it from the products, '
        'categories and pages that use it first.',
      ),
      findsOneWidget,
    );
    expect(shop.media.keys, [used]);

    // A photo added here goes first.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, 'Add an image');
    await tap(tester, 'Take a photo');
    expect(find.text('Image added to the shop.'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Image \d$')), findsOneWidget);
    expect(shop.media, hasLength(2));
  });

  testWidgets('gives a variation and a category their image', (tester) async {
    final size = shop.addAttribute('Size', ['S'])['id'] as int;
    final product = shop.addProduct(name: 'Akanjo', type: 'variable');
    product['attributes'] = [
      {
        'attribute_id': size,
        'name': 'Size',
        'term_ids': [shop.termId(size, 'S')],
        'visible': true,
        'variation': true,
      },
    ];
    final variation = shop.addVariation(
      product['id'] as int,
      values: [
        {'attribute_id': size, 'term_id': shop.termId(size, 'S')},
      ],
    );
    final photo = shop.addMedia(name: 'akanjo-s.jpg')['id'];
    await launch(tester);

    await tap(tester, 'Products');
    await tap(tester, 'Akanjo');
    await tap(tester, '1 variation');
    await tap(tester, 'Size: S');
    await tap(tester, 'Image of the variation');
    await tap(tester, "Choose among the shop's images");
    await tester.tap(find.bySemanticsLabel('Image 1'));
    await tester.pumpAndSettle();
    await tap(tester, 'Save');
    expect(find.text('Variation saved.'), findsOneWidget);
    expect(shop.variations[variation['id']]!['image_id'], photo);
    expect(
      find.byWidgetPredicate((w) => w is MediaThumbnail && w.id == photo),
      findsOneWidget,
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, 'Categories');
    await tap(tester, 'Add a category');
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Akanjo');
    await tap(tester, 'Image of the category');
    await tap(tester, 'Choose from the phone');
    await tap(tester, 'Create');
    expect(find.text('Category created.'), findsOneWidget);
    final category = shop.categories.values.single;
    expect(category['image_id'], isNotNull);
    expect(shop.media, contains(category['image_id']));
  });

  testWidgets('fits a small phone with large text, in French', (tester) async {
    tester.view
      ..physicalSize = const Size(640, 1136)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final product = shop.addProduct(name: 'Lamba');
    product['image_id'] = shop.addMedia()['id'];
    product['gallery_ids'] = [shop.addMedia()['id'], shop.addMedia()['id']];
    await launch(tester, locale: const Locale('fr'));

    await tap(tester, 'Produits');
    await tap(tester, 'Lamba');
    await reveal(tester, find.text('Galerie'));
    expect(tester.takeException(), isNull);
    await tap(tester, 'Image principale');
    expect(
      find.text('Choisir parmi les images de la boutique'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tap(tester, 'Choisir parmi les images de la boutique');
    expect(find.text('Choisir une image'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
