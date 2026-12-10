import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:madacommerce/src/data/auth/credential_store.dart';

/// A shop with the MadaCommerce API, served without a network: sign in, token
/// rotation, sessions and their revocation, as the plugin does them.
class FakeShop {
  FakeShop({this.host = 'tsena.mg'});

  final String host;

  /// Accounts: email → password.
  final passwords = <String, String>{'hery@tsena.mg': 'Secret 123'};

  /// Role of each account, or null for an account without a role.
  final roles = <String, String?>{'hery@tsena.mg': 'owner'};

  /// Sessions by ID.
  final sessions = <String, FakeSession>{};

  /// Every request, as "METHOD path".
  final requests = <String>[];

  /// When set, every request fails as without a network.
  bool offline = false;

  /// When set, the shop answers this status to every request.
  int? failWith;

  int _counter = 0;

  /// Products by ID, as the API returns them, with a `_version` for ETags.
  final products = <int, Map<String, dynamic>>{};
  int _productId = 100;

  /// Adds a product as if it had been created earlier.
  Map<String, dynamic> addProduct({
    String name = 'Lamba mena',
    String type = 'simple',
    String status = 'publish',
    String? priceType = 'fixed',
    String? price = '15000',
    String sku = '',
    bool compatible = true,
    List<String> reasons = const [],
    String modified = '2026-12-01T10:00:00Z',
  }) {
    final id = ++_productId;
    return products[id] = {
      'id': id,
      'type': type,
      'status': status,
      'name': name,
      'slug': name.toLowerCase().replaceAll(' ', '-'),
      'permalink': '$site/product/$id/',
      'description': '',
      'short_description': '',
      'sku': sku,
      'price_type': type == 'variable' ? null : priceType,
      'regular_price': type == 'variable' ? null : price,
      'image_id': null,
      'gallery_ids': <int>[],
      'category_ids': <int>[],
      'attributes': <Object>[],
      'variation_ids': <int>[],
      'date_created': modified,
      'date_modified': modified,
      'compatibility': {
        'is_compatible': compatible,
        'reasons': reasons,
        'invalid_variation_ids': <int>[],
      },
      '_version': 1,
    };
  }

  /// Changes a product as if from another device: its ETag changes.
  void changeElsewhere(int id, Map<String, Object?> fields) {
    products[id]!
      ..addAll(fields)
      ..update('_version', (version) => (version as int) + 1);
  }

  String get site => 'https://$host';

  http.Client get client => MockClient(_handle);

  /// Opens a session directly, as if the member had signed in earlier.
  FakeSession openSession({
    String email = 'hery@tsena.mg',
    String deviceName = 'Pixel 7',
  }) {
    final session = FakeSession(
      id: (++_counter).toRadixString(16).padLeft(32, '0'),
      email: email,
      deviceName: deviceName,
    );
    sessions[session.id] = session;
    _rotate(session);
    return session;
  }

  /// Stored credentials of [session], as the app keeps them.
  StoredCredentials credentialsOf(
    FakeSession session, {
    String role = 'owner',
  }) => StoredCredentials.fromJson({
    'site': site,
    'api_root': '$site/wp-json/',
    'refresh_token': session.refresh,
    'member': _user(session.email, role: role),
  })!;

  Future<http.Response> _handle(http.Request request) async {
    final path = request.url.path;
    requests.add('${request.method} $path');
    if (offline) {
      throw http.ClientException('Network is unreachable');
    }
    if (failWith != null) {
      return http.Response('<html>Error</html>', failWith!);
    }

    if (path == '/') {
      return http.Response(
        '',
        200,
        headers: {'link': '<$site/wp-json/>; rel="https://api.w.org/"'},
      );
    }
    const prefix = '/wp-json/madacommerce/v1';
    if (!path.startsWith(prefix)) {
      return _error(404, 'rest_no_route');
    }
    final route = path.substring(prefix.length);
    final body = request.body.isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;

    switch ((request.method, route)) {
      case ('GET', ''):
        return _json({'namespace': 'madacommerce/v1', 'routes': {}});
      case ('POST', '/auth/login'):
        return _login(body);
      case ('POST', '/auth/refresh'):
        return _refresh(body);
    }

    final session = _authenticate(request);
    if (session is http.Response) {
      return session;
    }
    final current = session as FakeSession;

    switch ((request.method, route)) {
      case ('POST', '/auth/logout'):
        current.revoked = 'session_expired';
        return http.Response('', 204);
      case ('GET', '/auth/sessions'):
        return _json({
          'data': [
            for (final s in sessions.values.where(
              (s) => s.email == current.email && s.revoked == null,
            ))
              {
                'id': s.id,
                'device_type': 'android',
                'device_name': s.deviceName,
                'created_at': '2026-12-01T10:00:00Z',
                'last_activity_at': '2026-12-10T08:00:00Z',
                'expires_at': '2027-01-09T08:00:00Z',
                'is_current': s == current,
              },
          ],
        });
      case ('POST', '/auth/sessions/revoke-others'):
        for (final s in sessions.values) {
          if (s.email == current.email && s != current) {
            s.revoked = 'session_expired';
          }
        }
        return http.Response('', 204);
      case ('GET', '/users/me'):
        return _json({'data': _user(current.email)});
    }
    if (route == '/products' || route.startsWith('/products/')) {
      return _products(request, route, body);
    }
    if (request.method == 'DELETE' && route.startsWith('/auth/sessions/')) {
      final target = sessions[route.split('/').last];
      if (target == null ||
          target.email != current.email ||
          target.revoked != null) {
        return _error(404, 'session_not_found');
      }
      target.revoked = 'session_expired';
      return http.Response('', 204);
    }
    return _error(404, 'rest_no_route');
  }

  http.Response _products(
    http.Request request,
    String route,
    Map<String, dynamic> body,
  ) {
    if (route == '/products') {
      return switch (request.method) {
        'GET' => _listProducts(request.url.queryParameters),
        'POST' => _createProduct(body),
        _ => _error(404, 'rest_no_route'),
      };
    }
    final product = products[int.tryParse(route.split('/').last)];
    if (product == null || product['status'] == 'trash') {
      return _error(404, 'product_not_found');
    }
    if (request.method == 'GET') {
      return _product(product);
    }
    final ifMatch = request.headers['If-Match'];
    if (ifMatch == null) {
      return _error(428, 'precondition_required');
    }
    if (ifMatch != _etag(product)) {
      return _error(412, 'precondition_failed');
    }
    if (request.method == 'DELETE') {
      product['status'] = 'trash';
      return http.Response('', 204);
    }
    if (product['compatibility']['is_compatible'] != true) {
      return _error(422, 'product_incompatible');
    }
    final errors = _validateProduct({...product, ...body}, body);
    if (errors.isNotEmpty) {
      return _validation(errors);
    }
    product
      ..addAll(body)
      ..update('_version', (version) => (version as int) + 1);
    if (product['price_type'] == 'on_request') {
      product['regular_price'] = null;
    }
    return _product(product);
  }

  http.Response _listProducts(Map<String, String> query) {
    final search = (query['search'] ?? '').toLowerCase();
    final page = int.parse(query['page'] ?? '1');
    final perPage = int.parse(query['per_page'] ?? '20');
    final matching = products.values
        .where((p) => p['status'] != 'trash')
        .where((p) => query['status'] == null || p['status'] == query['status'])
        .where(
          (p) =>
              search.isEmpty ||
              (p['name'] as String).toLowerCase().contains(search) ||
              (p['sku'] as String).toLowerCase().contains(search),
        )
        .toList();
    final byName = query['orderby'] == 'name';
    matching.sort(
      (a, b) => byName
          ? (a['name'] as String).compareTo(b['name'] as String)
          : (b['date_modified'] as String).compareTo(
              a['date_modified'] as String,
            ),
    );
    final total = matching.length;
    return _json({
      'data': [
        for (final product in matching.skip((page - 1) * perPage).take(perPage))
          _public(product),
      ],
      'meta': {
        'page': page,
        'per_page': perPage,
        'total': total,
        'total_pages': total == 0 ? 0 : (total + perPage - 1) ~/ perPage,
      },
    });
  }

  http.Response _createProduct(Map<String, dynamic> body) {
    final errors = _validateProduct(body, body);
    if (body['type'] != 'simple' && body['type'] != 'variable') {
      errors['type'] = ['Choose simple or variable.'];
    }
    if (errors.isNotEmpty) {
      return _validation(errors);
    }
    final product = addProduct(
      name: body['name'] as String,
      status: body['status'] as String? ?? 'draft',
      priceType:
          body['price_type'] as String? ??
          (body['regular_price'] == null ? 'on_request' : 'fixed'),
      price: body['regular_price'] as String?,
      sku: body['sku'] as String? ?? '',
      modified: '2026-12-10T08:00:00Z',
    );
    product
      ..['description'] = body['description'] ?? ''
      ..['short_description'] = body['short_description'] ?? '';
    return _json({'data': _public(product)}, 201);
  }

  Map<String, List<String>> _validateProduct(
    Map<String, dynamic> product,
    Map<String, dynamic> sent,
  ) {
    final errors = <String, List<String>>{};
    if ((product['name'] as String? ?? '').trim().isEmpty) {
      errors['name'] = ['The name is required.'];
    }
    final price = product['regular_price'];
    if (product['price_type'] == 'fixed' &&
        (price is! String || !RegExp(r'^[1-9]\d*$').hasMatch(price))) {
      errors['regular_price'] = ['The price must be greater than zero.'];
    }
    final sku = sent['sku'];
    if (sku is String &&
        sku.isNotEmpty &&
        products.values.any(
          (p) => p['sku'] == sku && p['id'] != product['id'],
        )) {
      errors['sku'] = ['This reference is already used.'];
    }
    return errors;
  }

  static String _etag(Map<String, dynamic> product) =>
      '"${product['id']}-${product['_version']}"';

  static Map<String, dynamic> _public(Map<String, dynamic> product) =>
      {...product}..remove('_version');

  static http.Response _product(Map<String, dynamic> product) => http.Response(
    jsonEncode({'data': _public(product)}),
    200,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'etag': _etag(product),
    },
  );

  static http.Response _validation(Map<String, List<String>> errors) => _json({
    'code': 'validation_error',
    'message': 'The submitted data is invalid.',
    'data': {'status': 422, 'errors': errors},
  }, 422);

  http.Response _login(Map<String, dynamic> body) {
    final email = body['email'];
    if (passwords[email] == null || passwords[email] != body['password']) {
      return _error(401, 'authentication_failed');
    }
    if (roles[email] == null) {
      return _error(403, 'forbidden');
    }
    final session = openSession(
      email: email as String,
      deviceName: body['device_name'] as String? ?? '',
    );
    return _tokens(session);
  }

  http.Response _refresh(Map<String, dynamic> body) {
    final token = body['refresh_token'];
    final session = sessions.values
        .where((s) => s.refresh == token || s.oldRefreshTokens.contains(token))
        .firstOrNull;
    if (session == null) {
      return _error(401, 'authentication_failed');
    }
    if (session.revoked != null) {
      return _error(
        session.revoked == 'session_expired' ? 401 : 403,
        session.revoked!,
      );
    }
    if (session.refresh != token) {
      session.revoked = 'session_expired';
      return _error(401, 'refresh_token_reused');
    }
    session.refreshes++;
    _rotate(session);
    return _tokens(session);
  }

  Object _authenticate(http.Request request) {
    final header = request.headers['Authorization'] ?? '';
    final session = sessions.values
        .where((s) => header == 'Bearer ${s.access}')
        .firstOrNull;
    if (session == null) {
      return _error(401, 'authentication_failed');
    }
    if (session.revoked != null) {
      return _error(
        session.revoked == 'session_expired' ? 401 : 403,
        session.revoked!,
      );
    }
    if (session.accessExpired) {
      return _error(401, 'authentication_failed');
    }
    return session;
  }

  void _rotate(FakeSession session) {
    final n = ++_counter;
    if (session.refresh.isNotEmpty) {
      session.oldRefreshTokens.add(session.refresh);
    }
    session
      ..access = '${session.id}.access$n'
      ..refresh = '${session.id}.refresh$n'
      ..accessExpired = false;
  }

  http.Response _tokens(FakeSession session) => _json({
    'data': {
      'access_token': session.access,
      'token_type': 'Bearer',
      'expires_in': 900,
      'refresh_token': session.refresh,
      'refresh_expires_in': 2592000,
      'user': _user(session.email),
    },
  });

  Map<String, dynamic> _user(String email, {String? role}) {
    final current = role ?? roles[email] ?? 'collaborator';
    return {
      'id': 7,
      'name': 'Hery',
      'email': email,
      'role': current,
      'locale': 'fr_FR',
      'capabilities': [
        'madacommerce_access',
        'madacommerce_manage_catalog',
        'madacommerce_manage_media',
        if (current == 'owner') ...[
          'madacommerce_manage_settings',
          'madacommerce_manage_members',
        ],
      ],
    };
  }

  static http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  static http.Response _error(int status, String code) => _json({
    'code': code,
    'message': 'Error $code.',
    'data': {'status': status},
  }, status);
}

class FakeSession {
  FakeSession({required this.id, required this.email, this.deviceName = ''});

  final String id;
  final String email;
  final String deviceName;
  String access = '';
  String refresh = '';
  final oldRefreshTokens = <String>[];

  /// Set to make the next request with the access token fail as expired.
  bool accessExpired = false;

  /// Why the session ended, as an error code, or null while it is open.
  String? revoked;

  /// Number of renewals.
  int refreshes = 0;
}

/// [CredentialStore] in memory.
class MemoryCredentialStore implements CredentialStore {
  MemoryCredentialStore([this.credentials, this.site]);

  StoredCredentials? credentials;
  Uri? site;
  int saves = 0;

  @override
  Future<StoredCredentials?> read() async => credentials;

  @override
  Future<void> save(StoredCredentials value) async {
    saves++;
    credentials = value;
    site = value.site;
  }

  @override
  Future<void> clear() async => credentials = null;

  @override
  Future<Uri?> lastSite() async => site;
}
