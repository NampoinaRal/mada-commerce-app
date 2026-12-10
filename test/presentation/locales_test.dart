import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/presentation/locales.dart';

void main() {
  test('uses the first language of the device the app is translated into', () {
    expect(resolveLocale(const [Locale('en', 'US')]), const Locale('en'));
    expect(
      resolveLocale(const [Locale('mg'), Locale('fr', 'MG')]),
      const Locale('fr'),
    );
    expect(
      resolveLocale(const [Locale('mg'), Locale('en'), Locale('fr')]),
      const Locale('en'),
    );
  });

  test('falls back to French', () {
    expect(resolveLocale(const [Locale('mg')]), const Locale('fr'));
    expect(resolveLocale(null), const Locale('fr'));
    expect(resolveLocale(const []), const Locale('fr'));
  });
}
