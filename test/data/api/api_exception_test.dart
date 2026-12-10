import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/data/api/api_exception.dart';

void main() {
  group('ApiException.fromResponse', () {
    test('reads the code, the message and the errors by field', () {
      final error = ApiException.fromResponse(
        statusCode: 422,
        body: {
          'code': 'validation_error',
          'message': 'The submitted data is invalid.',
          'data': {
            'status': 422,
            'errors': {
              'regular_price': ['The price must be greater than zero.'],
              'contact_channels.whatsapp.phone': ['Invalid number.', 3],
            },
          },
        },
      );

      expect(error.code, 'validation_error');
      expect(error.statusCode, 422);
      expect(error.message, 'The submitted data is invalid.');
      expect(error.fieldErrors, {
        'regular_price': ['The price must be greater than zero.'],
        'contact_channels.whatsapp.phone': ['Invalid number.'],
      });
      expect(error.isTransient, isFalse);
    });

    test('treats an answer without a code as unexpected', () {
      for (final body in [null, 'Bad gateway', <String, dynamic>{}]) {
        final error = ApiException.fromResponse(statusCode: 502, body: body);
        expect(error.code, ApiException.unexpectedResponse);
        expect(error.statusCode, 502);
      }
    });

    test('reads Retry-After in seconds or as a date', () {
      final now = DateTime.utc(2026, 12, 10, 8);
      ApiException limited(String header) => ApiException.fromResponse(
        statusCode: 429,
        body: {'code': 'rate_limited', 'message': ''},
        retryAfterHeader: header,
        now: now,
      );

      expect(limited('120').retryAfter, const Duration(minutes: 2));
      expect(
        limited('Thu, 10 Dec 2026 08:05:00 GMT').retryAfter,
        const Duration(minutes: 5),
      );
      expect(limited('soon').retryAfter, isNull);
      expect(limited('120').isTransient, isTrue);
    });

    test('tells conflicts and transient failures apart', () {
      const stale = ApiException(code: 'etag_mismatch', statusCode: 412);
      const missing = ApiException(
        code: 'precondition_required',
        statusCode: 428,
      );
      const offline = ApiException(code: ApiException.networkError);
      const misconfigured = ApiException(
        code: 'configuration_error',
        statusCode: 503,
      );

      expect(stale.isConflict, isTrue);
      expect(missing.isConflict, isTrue);
      expect(offline.isTransient, isTrue);
      expect(misconfigured.isTransient, isFalse);
    });
  });
}
