import 'dart:ui' show Locale, Size;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/presentation/app.dart';

void main() {
  Future<void> start(WidgetTester tester, List<Locale> locales) async {
    tester.platformDispatcher.localesTestValue = locales;
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(const ProviderScope(child: MadaCommerceApp()));
    await tester.pumpAndSettle();
  }

  testWidgets('opens on the welcome screen in the language of the device', (
    tester,
  ) async {
    await start(tester, const [Locale('en', 'US')]);

    expect(find.text('Your shop in your pocket'), findsOneWidget);
  });

  testWidgets('speaks French when the device language is not translated', (
    tester,
  ) async {
    await start(tester, const [Locale('mg', 'MG')]);

    expect(find.text('Votre boutique dans votre poche'), findsOneWidget);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await start(tester, const [Locale('fr')]);

    expect(tester.takeException(), isNull);
  });
}
