/// Smoke test of the app on a device or an emulator, against a real shop.
///
/// Run it with `tool/device_tests.sh`, which gives the shop and the account
/// of an Owner through `--dart-define`. The test creates its own category,
/// attribute and product, named with the time of the run.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:madacommerce/src/presentation/app.dart';
import 'package:material_ui/material_ui.dart';

const site = String.fromEnvironment('MADACOMMERCE_SITE');
const email = String.fromEnvironment('MADACOMMERCE_EMAIL');
const password = String.fromEnvironment('MADACOMMERCE_PASSWORD');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final stamp = DateTime.now().millisecondsSinceEpoch.toString().substring(7);

  Future<void> settle(WidgetTester tester) =>
      tester.pumpAndSettle(const Duration(milliseconds: 100));

  var failures = 0;

  /// Waits for [finder], the shop answering over the network. When it does
  /// not come, prints the texts of the screen and takes a screenshot of it.
  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    if (finder.evaluate().isEmpty) {
      final texts = find
          .byType(Text)
          .evaluate()
          .map((e) => (e.widget as Text).data ?? '')
          .where((text) => text.isNotEmpty);
      debugPrint('Not found: $finder');
      debugPrint('On the screen: ${texts.join(' | ')}');
      await binding.takeScreenshot('failure-${++failures}');
    }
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
    await tester.ensureVisible(finder.last);
    await settle(tester);
    return finder.last;
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(await reveal(tester, find.text(text)));
    await settle(tester);
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.enterText(
      await reveal(tester, find.widgetWithText(TextField, label)),
      text,
    );
    await settle(tester);
  }

  Future<void> screenshot(WidgetTester tester, String name) async {
    await settle(tester);
    await binding.takeScreenshot(name);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.pageBack();
    await settle(tester);
  }

  /// Starts the app as after a launch: a new state, read from the device.
  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(key: UniqueKey(), child: const MadaCommerceApp()),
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

  testWidgets('signs in, keeps the session and manages the catalogue', (
    tester,
  ) async {
    await launch(tester);
    await waitFor(tester, find.text('Sign in to your shop'));
    await screenshot(tester, '01-sign-in');

    await type(tester, 'Address of the shop', site);
    await type(tester, 'Email address', email);
    await type(tester, 'Password', password);
    await tap(tester, 'Sign in');
    await waitFor(tester, find.textContaining('Hello, '));
    await screenshot(tester, '02-home');

    // A new launch opens the session kept in the Android Keystore.
    await launch(tester);
    await waitFor(tester, find.textContaining('Hello, '));

    // Category.
    await tap(tester, 'Categories');
    await waitFor(tester, find.text('Add a category'));
    await tap(tester, 'Add a category');
    await type(tester, 'Name', 'Smoke $stamp');
    await tap(tester, 'Create');
    await waitFor(tester, find.text('Smoke $stamp'));
    await screenshot(tester, '03-categories');
    await back(tester);

    // Attribute and its values.
    await tap(tester, 'Attributes');
    await waitFor(tester, find.text('Add an attribute'));
    await tap(tester, 'Add an attribute');
    await tester.enterText(find.byType(TextField).last, 'Size $stamp');
    await tap(tester, 'Create');
    await waitFor(tester, find.text('Add a value'));
    for (final value in ['S', 'M']) {
      await tap(tester, 'Add a value');
      await tester.enterText(find.byType(TextField).last, value);
      await tap(tester, 'Add');
      await waitFor(tester, find.text(value));
    }
    await screenshot(tester, '04-attribute');
    await back(tester);
    await back(tester);

    // Product with variations.
    await tap(tester, 'Products');
    await waitFor(tester, find.text('Add a product'));
    await tap(tester, 'Add a product');
    await type(tester, 'Name', 'Akanjo $stamp');
    await type(tester, 'Short description', 'Cotton shirt');
    await tap(tester, 'With variations');
    await tap(tester, 'No category chosen');
    await waitFor(tester, find.text('Smoke $stamp'));
    await tap(tester, 'Smoke $stamp');
    await tap(tester, 'Done');
    await tap(tester, 'Add an attribute');
    await tap(tester, 'Size $stamp');
    await waitFor(tester, find.text('M'));
    await tap(tester, 'S');
    await tap(tester, 'M');
    await tap(tester, 'Done');
    await screenshot(tester, '05-new-product');
    await tap(tester, 'Create');
    await waitFor(tester, find.text('Product created.'));

    await tap(tester, 'No variation yet');
    await waitFor(tester, find.text('Add a variation'));
    await tap(tester, 'Add a variation');
    await tap(tester, 'Any Size $stamp');
    await tap(tester, 'M');
    await type(tester, 'Price in ariary', '25000');
    await screenshot(tester, '06-variation');
    await tap(tester, 'Add');
    await waitFor(tester, find.text('25 000 Ar'));
    await screenshot(tester, '07-variations');
    await back(tester);

    await waitFor(tester, find.text('1 variation'));
    await tap(tester, 'Published');
    await tap(tester, 'Save');
    await waitFor(tester, find.text('Product saved.'));
    await screenshot(tester, '08-published');
    await back(tester);
    await waitFor(tester, find.text('Akanjo $stamp'));
    await screenshot(tester, '09-products');
    await back(tester);

    // Sessions, with the name of this device.
    await tap(tester, 'My sessions');
    await waitFor(tester, find.textContaining('This device'));
    await screenshot(tester, '10-sessions');
    await back(tester);

    await tap(tester, 'Sign out');
    await waitFor(tester, find.text('Sign in to your shop'));
    expect(await const FlutterSecureStorage().readAll(), {
      'madacommerce.last_site': isNotEmpty,
    });
  });
}
