/// Smoke test of the app on a device or an emulator, against a real shop.
///
/// Run it with `tool/device_tests.sh`, which gives the shop and the account
/// of an Owner through `--dart-define`. The test creates its own category,
/// attribute and product, named with the time of the run.
///
/// It runs in the language of the device: the texts it looks for come from
/// the translations of the app.
library;

import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:madacommerce/l10n/app_localizations.dart';
import 'package:madacommerce/src/application/catalog/media_controller.dart';
import 'package:madacommerce/src/data/catalog/photo_picker.dart';
import 'package:madacommerce/src/data/catalog/price.dart';
import 'package:madacommerce/src/presentation/app.dart';
import 'package:madacommerce/src/presentation/media/media_image.dart';
import 'package:material_ui/material_ui.dart';

const site = String.fromEnvironment('MADACOMMERCE_SITE');
const email = String.fromEnvironment('MADACOMMERCE_EMAIL');
const password = String.fromEnvironment('MADACOMMERCE_PASSWORD');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final stamp = DateTime.now().millisecondsSinceEpoch.toString().substring(7);

  // The language the app shows on this device, English otherwise.
  final language = binding.platformDispatcher.locale.languageCode;
  final l10n = lookupAppLocalizations(
    AppLocalizations.supportedLocales.any((l) => l.languageCode == language)
        ? Locale(language)
        : const Locale('en'),
  );

  Future<void> settle(WidgetTester tester) =>
      tester.pumpAndSettle(const Duration(milliseconds: 100));

  var failures = 0;

  /// An image of the shop, loaded from the network and shown.
  final loadedImage = find.descendant(
    of: find.byType(MediaThumbnail),
    matching: find.byWidgetPredicate((w) => w is RawImage && w.image != null),
  );

  /// Prints the texts of the screen after [reason], and takes a screenshot
  /// of it.
  Future<void> describeScreen(String reason) async {
    final texts = find
        .byType(Text)
        .evaluate()
        .map((e) => (e.widget as Text).data ?? '')
        .where((text) => text.isNotEmpty);
    debugPrint(reason);
    debugPrint('On the screen: ${texts.join(' | ')}');
    await binding.takeScreenshot('failure-${++failures}');
  }

  /// When [finder] finds nothing, describes the screen.
  Future<void> explainMissing(Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await describeScreen('Not found: $finder');
    }
  }

  /// Waits for [finder], the shop answering over the network. When it does
  /// not come, prints the texts of the screen and takes a screenshot of it.
  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    await explainMissing(finder);
    expect(finder, findsWidgets);
  }

  /// Scrolls the screen, down then up, until [finder] is built and visible:
  /// after typing, the keyboard may have scrolled it away.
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
    await explainMissing(finder);
    await tester.ensureVisible(finder.last);
    await settle(tester);
    return finder.last;
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(await reveal(tester, find.text(text)));
    await settle(tester);
  }

  /// Closes the keyboard of the device, as a member does before scrolling
  /// on: while it moves, the screen keeps the focused field in sight.
  Future<void> closeKeyboard(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    for (var i = 0; i < 30 && tester.view.viewInsets.bottom > 0; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await settle(tester);
  }

  /// Types [text] in the field [label] as a member does: taps the field,
  /// types, then closes the keyboard.
  Future<void> type(WidgetTester tester, String label, String text) async {
    final field = find.widgetWithText(TextField, label);
    await tester.tap(await reveal(tester, field));
    await settle(tester);
    await tester.enterText(field.last, text);
    await closeKeyboard(tester);
  }

  /// Answers the text dialog with [text], then taps [action]. The keyboard
  /// of a phone may send the answer first, with its own button: the dialog
  /// is then closed already.
  Future<void> answerDialog(
    WidgetTester tester,
    String text,
    String action,
  ) async {
    await tester.enterText(find.byType(TextField).last, text);
    await settle(tester);
    final button = find.widgetWithText(TextButton, action);
    if (button.evaluate().isNotEmpty) {
      await tester.tap(button.last);
      await settle(tester);
    }
  }

  Future<void> screenshot(WidgetTester tester, String name) async {
    await settle(tester);
    await binding.takeScreenshot(name);
  }

  /// Taps the back arrow of the screen. `pageBack()` finds it by its
  /// English tooltip only.
  Future<void> back(WidgetTester tester) async {
    await tester.tap(find.byType(BackButton).last);
    await settle(tester);
  }

  /// Starts the app as after a launch: a new state, read from the device.
  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [photoPickerProvider.overrideWithValue(_DrawnPhotos())],
        child: const MadaCommerceApp(),
      ),
    );
    await settle(tester);
  }

  setUpAll(() async {
    assert(
      site.isNotEmpty && email.isNotEmpty && password.isNotEmpty,
      'Give MADACOMMERCE_SITE, MADACOMMERCE_EMAIL and MADACOMMERCE_PASSWORD.',
    );
    await binding.convertFlutterSurfaceToImage();
    // Starts signed out, whatever an earlier run left.
    await const FlutterSecureStorage().deleteAll();
  });

  /// The path of a member through the app.
  Future<void> path(WidgetTester tester) async {
    await launch(tester);
    await waitFor(tester, find.text(l10n.signInTitle));
    await screenshot(tester, '01-sign-in');

    await type(tester, l10n.signInAddress, site);
    await type(tester, l10n.signInEmail, email);
    await type(tester, l10n.signInPassword, password);
    await tap(tester, l10n.signInSubmit);
    await waitFor(tester, find.textContaining(l10n.homeGreeting('')));
    await screenshot(tester, '02-home');

    // A new launch opens the session kept in the Android Keystore.
    await launch(tester);
    await waitFor(tester, find.textContaining(l10n.homeGreeting('')));

    // Category.
    await tap(tester, l10n.homeCategories);
    await waitFor(tester, find.text(l10n.categoriesAdd));
    await tap(tester, l10n.categoriesAdd);
    await type(tester, l10n.categoryName, 'Smoke $stamp');
    await tap(tester, l10n.productCreate);
    await waitFor(tester, find.text('Smoke $stamp'));
    await screenshot(tester, '03-categories');
    await back(tester);

    // Attribute and its values.
    await tap(tester, l10n.homeAttributes);
    await waitFor(tester, find.text(l10n.attributesAdd));
    await tap(tester, l10n.attributesAdd);
    await answerDialog(tester, 'Size $stamp', l10n.productCreate);
    await waitFor(tester, find.text(l10n.attributeAddValue));
    for (final value in ['S', 'M']) {
      await tap(tester, l10n.attributeAddValue);
      await answerDialog(tester, value, l10n.add);
      await waitFor(tester, find.text(value));
    }
    await screenshot(tester, '04-attribute');
    await back(tester);
    await back(tester);

    // Product with variations.
    await tap(tester, l10n.homeProducts);
    await waitFor(tester, find.text(l10n.productsAdd));
    await tap(tester, l10n.productsAdd);
    await type(tester, l10n.productName, 'Akanjo $stamp');
    await type(tester, l10n.productShortDescription, 'Cotton shirt');
    await tap(tester, l10n.productTypeVariable);
    await tap(tester, l10n.productNoCategory);
    await waitFor(tester, find.text('Smoke $stamp'));
    await tap(tester, 'Smoke $stamp');
    await tap(tester, l10n.attributeDone);
    await tap(tester, l10n.productAddAttribute);
    await tap(tester, 'Size $stamp');
    await waitFor(tester, find.text('M'));
    await tap(tester, 'S');
    await tap(tester, 'M');
    await tap(tester, l10n.attributeDone);

    // A main image sent to the shop, then shown from it over the network.
    await tap(tester, l10n.productMainImage);
    await tap(tester, l10n.imageTakePhoto);
    await waitFor(tester, find.text(l10n.imageChange));
    await waitFor(tester, loadedImage);
    // The same image in the gallery, chosen among the shop's images.
    await tester.tap(
      await reveal(tester, find.byTooltip(l10n.imageGalleryAdd)),
    );
    await settle(tester);
    await tap(tester, l10n.imageFromShop);
    await waitFor(tester, find.bySemanticsLabel(l10n.imagesItem(1)));
    await tester.tap(find.bySemanticsLabel(l10n.imagesItem(1)));
    await settle(tester);
    await waitFor(tester, find.byTooltip(l10n.imageGalleryRemove(1)));
    await screenshot(tester, '05-new-product');
    await tap(tester, l10n.productCreate);
    await waitFor(tester, find.text(l10n.productCreated));

    await tap(tester, l10n.productVariationsSummary(0));
    await waitFor(tester, find.text(l10n.variationsAdd));
    await tap(tester, l10n.variationsAdd);
    await tap(tester, l10n.variationAnyValue('Size $stamp'));
    await tap(tester, 'M');
    await type(tester, l10n.productAmount, '25000');
    await screenshot(tester, '06-variation');
    await tap(tester, l10n.add);
    await waitFor(tester, find.text(formatPrice('25000')));
    await screenshot(tester, '07-variations');
    await back(tester);

    await waitFor(tester, find.text(l10n.productVariationsSummary(1)));
    await tap(tester, l10n.productPublishSwitch);
    await tap(tester, l10n.productSave);
    await waitFor(tester, find.text(l10n.productSaved));
    await screenshot(tester, '08-published');
    await back(tester);
    await waitFor(tester, find.text('Akanjo $stamp'));
    await waitFor(tester, loadedImage);
    await screenshot(tester, '09-products');
    await back(tester);

    // The images of the shop.
    await tap(tester, l10n.homeImages);
    await waitFor(tester, loadedImage);
    await screenshot(tester, '10-images');
    await back(tester);

    // The settings of the shop, read and left unchanged.
    await tap(tester, l10n.homeSettings);
    await waitFor(tester, find.text(l10n.settingsShopName));
    await screenshot(tester, '11-settings');
    await back(tester);

    // The members, then an invitation sent and cancelled.
    await tap(tester, l10n.homeMembers);
    await waitFor(tester, find.textContaining(l10n.memberYou('')));
    await screenshot(tester, '12-members');
    final invited = 'smoke-$stamp@example.com';
    await tap(tester, l10n.invitationsAdd);
    await answerDialog(tester, invited, l10n.inviteSend);
    // Sent, or saved without its email on a site that sends none.
    final actions = find.byTooltip(l10n.invitationActions(invited));
    await waitFor(tester, actions);
    await screenshot(tester, '13-invitation');
    await tester.tap(actions);
    await settle(tester);
    await tap(tester, l10n.invitationCancel);
    await tester.tap(find.text(l10n.invitationCancel).last);
    await settle(tester);
    await waitFor(tester, find.text(l10n.invitationCancelDone(invited)));
    await back(tester);

    // Sessions, with the name of this device.
    await tap(tester, l10n.homeSessions);
    await waitFor(tester, find.textContaining(l10n.sessionsThisDevice));
    await screenshot(tester, '14-sessions');
    await back(tester);

    await tap(tester, l10n.homeSignOut);
    await waitFor(tester, find.text(l10n.signInTitle));
    expect(await const FlutterSecureStorage().readAll(), {
      'madacommerce.last_site': isNotEmpty,
    });
  }

  testWidgets('signs in, keeps the session and manages the catalogue', (
    tester,
  ) async {
    try {
      await path(tester);
    } catch (_) {
      await describeScreen('Failed');
      rethrow;
    }
  });
}

/// Photos drawn by the test, in place of the camera and the photos of the
/// phone, which a test cannot drive: a coloured PNG of 800 × 600 pixels.
class _DrawnPhotos implements PhotoPicker {
  @override
  Future<PickedPhoto?> pick(PhotoSource source) async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..drawRect(
        const Rect.fromLTWH(0, 0, 800, 600),
        Paint()..color = const Color(0xFF00695C),
      )
      ..drawCircle(
        const Offset(400, 300),
        180,
        Paint()..color = const Color(0xFFFFC107),
      );
    final image = await recorder.endRecording().toImage(800, 600);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    return PickedPhoto(
      bytes: png!.buffer.asUint8List(),
      name: '${source.name}.png',
    );
  }
}
