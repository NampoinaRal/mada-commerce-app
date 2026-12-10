import 'dart:ui' show Locale;

import '../../l10n/app_localizations.dart';

/// Language of the app when the device uses one the app is not translated
/// into.
const fallbackLocale = Locale('fr');

/// The language of the app: the first language of the device the app is
/// translated into, or French.
Locale resolveLocale(List<Locale>? deviceLocales) {
  for (final device in deviceLocales ?? const <Locale>[]) {
    for (final supported in AppLocalizations.supportedLocales) {
      if (supported.languageCode == device.languageCode) {
        return supported;
      }
    }
  }
  return fallbackLocale;
}
