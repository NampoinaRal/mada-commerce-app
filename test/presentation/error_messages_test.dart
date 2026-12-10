import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/l10n/app_localizations.dart';
import 'package:madacommerce/src/data/api/api_exception.dart';
import 'package:madacommerce/src/presentation/error_messages.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final fr = lookupAppLocalizations(const Locale('fr'));

  test('explains the failures without an answer of the API', () {
    expect(
      apiErrorMessage(en, const ApiException(code: ApiException.networkError)),
      en.errorNetwork,
    );
    expect(
      apiErrorMessage(fr, const ApiException(code: ApiException.timeout)),
      fr.errorTimeout,
    );
    expect(
      apiErrorMessage(
        en,
        const ApiException(
          code: ApiException.unexpectedResponse,
          statusCode: 502,
        ),
      ),
      en.errorUnexpected,
    );
  });

  test('tells how long to wait after too many attempts', () {
    ApiException limited(Duration? wait) => ApiException(
      code: 'rate_limited',
      statusCode: 429,
      message: 'Too many attempts.',
      retryAfter: wait,
    );

    expect(
      apiErrorMessage(en, limited(const Duration(seconds: 30))),
      'Too many attempts. Try again in 1 minute.',
    );
    expect(
      apiErrorMessage(fr, limited(const Duration(seconds: 301))),
      'Trop de tentatives. Réessayez dans 6 minutes.',
    );
    expect(
      apiErrorMessage(en, limited(null)),
      'Too many attempts. Try again in 1 minute.',
    );
  });

  test('explains conflicts in the language of the app', () {
    expect(
      apiErrorMessage(
        fr,
        const ApiException(
          code: 'etag_mismatch',
          statusCode: 412,
          message: 'The resource was changed.',
        ),
      ),
      fr.errorConflict,
    );
  });

  test('shows the message of the API for business errors', () {
    expect(
      apiErrorMessage(
        en,
        const ApiException(
          code: 'last_variation_protected',
          statusCode: 409,
          message: 'The last valid variation of a published product cannot be deleted.',
        ),
      ),
      'The last valid variation of a published product cannot be deleted.',
    );
  });

  test('falls back on its own messages', () {
    expect(
      apiErrorMessage(
        en,
        const ApiException(code: 'forbidden', statusCode: 403),
      ),
      en.errorForbidden,
    );
    expect(
      apiErrorMessage(
        en,
        const ApiException(
          code: 'internal_error',
          statusCode: 500,
          message: 'PHP Fatal error in /var/www/…',
        ),
      ),
      en.errorServer,
    );
    expect(
      apiErrorMessage(en, const ApiException(code: 'odd', statusCode: 418)),
      en.errorUnknown,
    );
  });
}
