import 'dart:io' show HttpDate, HttpException;

/// A request to the MadaCommerce API that did not succeed.
///
/// [code] is the stable code of the API, such as `product_not_found`, or one of
/// the codes of the app for failures without an answer of the API:
/// [networkError], [timeout] and [unexpectedResponse].
class ApiException implements Exception {
  /// Creates the exception.
  const ApiException({
    required this.code,
    this.statusCode,
    this.message = '',
    this.fieldErrors = const {},
    this.retryAfter,
  });

  /// The shop could not be reached: no connection, or the server did not
  /// answer.
  static const networkError = 'network_error';

  /// The shop took too long to answer.
  static const timeout = 'timeout';

  /// The answer is not one of the MadaCommerce API, for example the page of a
  /// host or of a firewall.
  static const unexpectedResponse = 'unexpected_response';

  /// Stable code of the failure.
  final String code;

  /// HTTP status, or null when the API did not answer.
  final int? statusCode;

  /// Message of the API, in the language of the member on the site. Empty for
  /// the failures of the app.
  final String message;

  /// Messages of a `validation_error`, by field, such as `regular_price` or
  /// `contact_channels.whatsapp.phone`.
  final Map<String, List<String>> fieldErrors;

  /// How long to wait before trying again, after a `429 rate_limited`.
  final Duration? retryAfter;

  /// Whether the request may succeed when sent again as it is.
  bool get isTransient =>
      code == networkError ||
      code == timeout ||
      statusCode == 429 ||
      (statusCode != null && statusCode! >= 500 && statusCode != 503);

  /// Whether the resource changed since it was read (`412`), or a change was
  /// sent without the version read (`428`).
  bool get isConflict => statusCode == 412 || statusCode == 428;

  /// Reads an error answer of the API.
  ///
  /// [body] is the decoded JSON, or null when the answer is not JSON.
  factory ApiException.fromResponse({
    required int statusCode,
    required Object? body,
    String? retryAfterHeader,
    DateTime? now,
  }) {
    if (body is! Map<String, dynamic> || body['code'] is! String) {
      return ApiException(code: unexpectedResponse, statusCode: statusCode);
    }

    final data = body['data'];
    final errors = <String, List<String>>{};
    if (data is Map<String, dynamic> && data['errors'] is Map) {
      (data['errors'] as Map).forEach((field, messages) {
        if (field is String && messages is List) {
          errors[field] = messages.whereType<String>().toList();
        }
      });
    }

    return ApiException(
      code: body['code'] as String,
      statusCode: statusCode,
      message: body['message'] is String ? body['message'] as String : '',
      fieldErrors: errors,
      retryAfter: _retryAfter(retryAfterHeader, now ?? DateTime.now()),
    );
  }

  /// Reads `Retry-After`: a number of seconds or an HTTP date.
  static Duration? _retryAfter(String? header, DateTime now) {
    if (header == null || header.trim().isEmpty) {
      return null;
    }
    final seconds = int.tryParse(header.trim());
    if (seconds != null) {
      return seconds < 0 ? Duration.zero : Duration(seconds: seconds);
    }
    try {
      final wait = HttpDate.parse(header.trim()).difference(now);
      return wait.isNegative ? Duration.zero : wait;
    } on FormatException {
      return null;
    } on HttpException {
      return null;
    }
  }

  @override
  String toString() =>
      'ApiException($code${statusCode == null ? '' : ', $statusCode'})';
}
