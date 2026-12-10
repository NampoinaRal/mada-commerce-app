import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:http/http.dart' as http;

import 'api_exception.dart';
import 'api_root.dart';

/// Gives the access token of the signed-in member to the API client, and
/// renews it when the API refuses it.
///
/// Implemented by the authentication of the app.
abstract interface class AccessTokens {
  /// The current access token, or null when no member is signed in.
  Future<String?> accessToken();

  /// Renews the access token after the API refused [rejected] as expired.
  ///
  /// Returns whether a new access token is available. Several requests may be
  /// refused at the same time: the implementation renews once, and answers
  /// true at once when the current token is no longer [rejected].
  Future<bool> renew(String rejected);

  /// The API refused a request because the session ended: closed from
  /// another device, password changed, or access of the member removed.
  Future<void> sessionEnded(ApiException reason);
}

/// Errors of a request with an access token telling that the session ended.
///
/// A `403 forbidden` is not one of them: the member lacks a permission, their
/// session goes on.
const sessionEndedCodes = {
  'session_expired',
  'refresh_token_reused',
  'account_disabled',
  'access_revoked',
};

/// A resource read or written, with its version for later changes.
class ApiResource<T> {
  /// Creates the resource.
  const ApiResource(this.data, {this.etag});

  /// The resource.
  final T data;

  /// Version of the resource, sent back in `If-Match` to change or delete it.
  final String? etag;
}

/// A page of a collection.
class ApiPage<T> {
  /// Creates the page.
  const ApiPage({
    required this.items,
    required this.total,
    required this.totalPages,
    required this.page,
    required this.perPage,
  });

  /// Items of the page.
  final List<T> items;

  /// Number of items of the whole collection.
  final int total;

  /// Number of pages.
  final int totalPages;

  /// Number of this page, from 1.
  final int page;

  /// Most items per page.
  final int perPage;

  /// Whether another page follows.
  bool get hasNextPage => page < totalPages;
}

/// Reads a JSON object of the API into a model.
typedef JsonParser<T> = T Function(Map<String, dynamic> json);

/// Client of the MadaCommerce API (`madacommerce/v1`) of one shop.
///
/// Follows the contract of the API: `data` / `meta` envelope, stable error
/// codes, ETag and `If-Match` on changes, and `Authorization: Bearer` with the
/// access token of the member. When the API refuses an expired access token,
/// the client renews it once through [AccessTokens] and sends the request
/// again.
class ApiClient {
  /// Creates the client of the shop at [root].
  ApiClient({
    required this.root,
    required http.Client httpClient,
    this.tokens,
    this.timeout = const Duration(seconds: 30),
    this.uploadTimeout = const Duration(minutes: 3),
  }) : _http = httpClient;

  /// Root of the REST API of the shop.
  final ApiRoot root;

  /// Access token of the member, or null for requests without a member, such
  /// as signing in.
  final AccessTokens? tokens;

  /// Longest wait for an answer.
  final Duration timeout;

  /// Longest wait for the answer to an upload.
  final Duration uploadTimeout;

  final http.Client _http;

  /// Reads a resource.
  Future<ApiResource<T>> get<T>(
    String route, {
    required JsonParser<T> parse,
    Map<String, String> query = const {},
  }) async {
    final response = await _send('GET', route, query: query);
    return ApiResource(
      _parse(parse, _object(response), response.statusCode),
      etag: response.etag,
    );
  }

  /// Reads a page of a collection.
  Future<ApiPage<T>> list<T>(
    String route, {
    required JsonParser<T> parse,
    Map<String, String> query = const {},
  }) async {
    final response = await _send('GET', route, query: query);
    final data = response.body?['data'];
    final meta = response.body?['meta'];
    if (data is! List || meta is! Map<String, dynamic>) {
      throw _unexpected(response.statusCode);
    }

    int count(String key) => meta[key] is int
        ? meta[key] as int
        : throw _unexpected(response.statusCode);

    return ApiPage(
      items: data
          .map(
            (item) => item is Map<String, dynamic>
                ? _parse(parse, item, response.statusCode)
                : throw _unexpected(response.statusCode),
          )
          .toList(),
      total: count('total'),
      totalPages: count('total_pages'),
      page: count('page'),
      perPage: count('per_page'),
    );
  }

  /// Reads a list given whole, without pages, such as the sessions of the
  /// member.
  Future<List<T>> getAll<T>(
    String route, {
    required JsonParser<T> parse,
  }) async {
    final response = await _send('GET', route);
    final data = response.body?['data'];
    if (data is! List) {
      throw _unexpected(response.statusCode);
    }
    return data
        .map(
          (item) => item is Map<String, dynamic>
              ? _parse(parse, item, response.statusCode)
              : throw _unexpected(response.statusCode),
        )
        .toList();
  }

  /// Creates a resource, or runs an operation that is not a change of a
  /// resource, such as signing in.
  ///
  /// [authenticated] is false for the requests sent without a member.
  Future<ApiResource<T>> post<T>(
    String route, {
    required JsonParser<T> parse,
    Object? body,
    bool authenticated = true,
  }) async {
    final response = await _send(
      'POST',
      route,
      body: body,
      authenticated: authenticated,
    );
    return ApiResource(
      _parse(parse, _object(response), response.statusCode),
      etag: response.etag,
    );
  }

  /// Sends a POST whose answer has no content, such as signing out.
  Future<void> postWithoutContent(String route, {Object? body}) =>
      _send('POST', route, body: body);

  /// Changes the fields of [body] of a resource read at version [etag].
  Future<ApiResource<T>> patch<T>(
    String route, {
    required String etag,
    required Map<String, Object?> body,
    required JsonParser<T> parse,
  }) async {
    final response = await _send('PATCH', route, body: body, etag: etag);
    return ApiResource(
      _parse(parse, _object(response), response.statusCode),
      etag: response.etag,
    );
  }

  /// Deletes a resource read at version [etag], when the API asks for it.
  Future<void> delete(String route, {String? etag}) =>
      _send('DELETE', route, etag: etag);

  /// Sends a file as `multipart/form-data`, with the text [fields], and
  /// reads the resource created.
  ///
  /// An upload may take longer than another request on a slow connection:
  /// it waits up to [uploadTimeout].
  Future<ApiResource<T>> upload<T>(
    String route, {
    required FileUpload file,
    Map<String, String> fields = const {},
    required JsonParser<T> parse,
  }) async {
    final response = await _send(
      'POST',
      route,
      upload: (file: file, fields: fields),
    );
    return ApiResource(
      _parse(parse, _object(response), response.statusCode),
      etag: response.etag,
    );
  }

  Map<String, dynamic> _object(_Response response) {
    final data = response.body?['data'];
    if (data is! Map<String, dynamic>) {
      throw _unexpected(response.statusCode);
    }
    return data;
  }

  /// Reads a model, telling an answer the app cannot read as unexpected.
  T _parse<T>(JsonParser<T> parse, Map<String, dynamic> json, int status) {
    try {
      return parse(json);
    } on FormatException {
      throw _unexpected(status);
    } on TypeError {
      throw _unexpected(status);
    }
  }

  ApiException _unexpected(int statusCode) => ApiException(
    code: ApiException.unexpectedResponse,
    statusCode: statusCode,
  );

  Future<_Response> _send(
    String method,
    String route, {
    Map<String, String> query = const {},
    Object? body,
    _Upload? upload,
    String? etag,
    bool authenticated = true,
    bool renewed = false,
  }) async {
    final token = authenticated ? await tokens?.accessToken() : null;

    // A request can be sent only once: it is built again after a renewal.
    final http.BaseRequest request;
    if (upload != null) {
      request = http.MultipartRequest(method, root.uri(route, query))
        ..fields.addAll(upload.fields)
        ..files.add(
          http.MultipartFile.fromBytes(
            upload.file.field,
            upload.file.bytes,
            filename: upload.file.filename,
          ),
        );
    } else {
      final json = http.Request(method, root.uri(route, query));
      if (body != null) {
        json.headers['Content-Type'] = 'application/json; charset=utf-8';
        json.body = jsonEncode(body);
      }
      request = json;
    }
    request.headers['Accept'] = 'application/json';
    if (token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (etag != null) {
      request.headers['If-Match'] = etag;
    }

    final wait = upload != null ? uploadTimeout : timeout;
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _http.send(request).timeout(wait),
      ).timeout(wait);
    } on TimeoutException {
      throw const ApiException(code: ApiException.timeout);
    } on SocketException {
      throw const ApiException(code: ApiException.networkError);
    } on http.ClientException {
      throw const ApiException(code: ApiException.networkError);
    }

    final status = response.statusCode;
    if (status == 204) {
      return _Response(status, null, response.headers['etag']);
    }

    final decoded = _decode(response);
    if (status >= 200 && status < 300) {
      if (decoded is! Map<String, dynamic>) {
        throw _unexpected(status);
      }
      return _Response(status, decoded, response.headers['etag']);
    }

    final error = ApiException.fromResponse(
      statusCode: status,
      body: decoded,
      retryAfterHeader: response.headers['retry-after'],
    );

    // An expired access token: renewed once, then the request is sent again.
    if (status == 401 &&
        error.code == 'authentication_failed' &&
        token != null &&
        !renewed &&
        await tokens!.renew(token)) {
      return _send(
        method,
        route,
        query: query,
        body: body,
        upload: upload,
        etag: etag,
        authenticated: authenticated,
        renewed: true,
      );
    }

    if (token != null && sessionEndedCodes.contains(error.code)) {
      await tokens!.sessionEnded(error);
    }

    throw error;
  }

  static Object? _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) {
      return null;
    }
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return null;
    }
  }
}

/// A file sent in the field [field] of a `multipart/form-data` request.
class FileUpload {
  const FileUpload({
    required this.field,
    required this.bytes,
    required this.filename,
  });

  final String field;
  final List<int> bytes;

  /// Name of the file, whose extension the server may read.
  final String filename;
}

typedef _Upload = ({FileUpload file, Map<String, String> fields});

class _Response {
  const _Response(this.statusCode, this.body, this.etag);

  final int statusCode;
  final Map<String, dynamic>? body;
  final String? etag;
}
