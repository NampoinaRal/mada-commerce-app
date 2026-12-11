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

  /// Categories by ID, as the API returns them, with a `_version`.
  final categories = <int, Map<String, dynamic>>{};

  /// Global attributes by ID.
  final attributes = <int, Map<String, dynamic>>{};

  /// Values of each global attribute: attribute ID → term ID → term.
  final terms = <int, Map<int, Map<String, dynamic>>>{};

  /// Variations by ID.
  final variations = <int, Map<String, dynamic>>{};

  int _taxonomyId = 10;

  /// Images by ID, as the API returns them.
  final media = <int, Map<String, dynamic>>{};
  int _mediaId = 500;

  /// Largest image the shop accepts, in bytes.
  int maxMediaSize = 10 * 1024 * 1024;

  /// Files received by `POST /media`: name and size.
  final uploads = <({String filename, int size, String altText})>[];

  /// Products by ID, as the API returns them, with a `_version` for ETags.
  final products = <int, Map<String, dynamic>>{};
  int _productId = 100;

  /// Settings of the shop.
  final settings = <String, dynamic>{
    'shop_name': 'Tsena',
    'contact_channels': {
      'whatsapp': {'enabled': false, 'phone': ''},
      'messenger': {'enabled': false, 'url': ''},
    },
    '_version': 1,
  };

  /// Members by ID; Hery, who signs in, is the Owner 7.
  final members = <int, Map<String, dynamic>>{
    7: {
      'id': 7,
      'email': 'hery@tsena.mg',
      'display_name': 'Hery',
      'first_name': '',
      'last_name': '',
      'role': 'owner',
      'status': 'active',
      '_version': 1,
    },
  };
  int _memberId = 20;

  /// Invitations by ID.
  final invitations = <int, Map<String, dynamic>>{};
  int _invitationId = 300;

  /// Addresses that received an invitation email, in order.
  final invitationEmails = <String>[];

  /// When set, the site cannot send emails.
  bool mailFails = false;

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
    final multipart = (request.headers['content-type'] ?? '').startsWith(
      'multipart/form-data',
    );
    final body = multipart || request.body.isEmpty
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
    if (RegExp(r'^/products/\d+/variations').hasMatch(route)) {
      return _variations(request, route, body);
    }
    if (route == '/products' || route.startsWith('/products/')) {
      return _products(request, route, body);
    }
    if (route == '/categories' || route.startsWith('/categories/')) {
      return _categories(request, route, body);
    }
    if (route == '/attributes' || route.startsWith('/attributes/')) {
      return _attributes(request, route, body);
    }
    if (route == '/media' || route.startsWith('/media/')) {
      return _media(request, route);
    }
    if (route == '/settings') {
      return _settings(request, body);
    }
    if (route == '/users' || route.startsWith('/users/')) {
      return _members(request, route, body, current);
    }
    if (route == '/invitations' || route.startsWith('/invitations/')) {
      return _invitations(request, route, body);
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
    if (product['type'] == 'variable' &&
        body['status'] == 'publish' &&
        !_hasValidVariation(product)) {
      return _error(422, 'variation_required');
    }
    // A status chosen by a member replaces the automatic publication.
    if (body.containsKey('status')) {
      product.remove('_publish_when_ready');
    }
    product
      ..addAll(body)
      ..update('_version', (version) => (version as int) + 1);
    _nameAttributes(product);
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
    if (body['type'] == 'variable' && body['status'] == 'publish') {
      return _error(422, 'variation_required');
    }
    // Without a status, a simple product is published, and a variable one
    // waits for its first valid variation, as the plugin does.
    final waits = body['type'] == 'variable' && body['status'] == null;
    final product = addProduct(
      type: body['type'] as String,
      name: body['name'] as String,
      status:
          body['status'] as String? ??
          (body['type'] == 'variable' ? 'draft' : 'publish'),
      priceType:
          body['price_type'] as String? ??
          (body['regular_price'] == null ? 'on_request' : 'fixed'),
      price: body['regular_price'] as String?,
      sku: body['sku'] as String? ?? '',
      modified: '2026-12-10T08:00:00Z',
    );
    product
      ..['description'] = body['description'] ?? ''
      ..['short_description'] = body['short_description'] ?? ''
      ..['category_ids'] = body['category_ids'] ?? <int>[]
      ..['image_id'] = body['image_id']
      ..['gallery_ids'] = body['gallery_ids'] ?? <int>[]
      ..['attributes'] = body['attributes'] ?? <Object>[];
    _nameAttributes(product);
    if (waits) {
      product['_publish_when_ready'] = true;
    }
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
    for (final id in sent['category_ids'] as List? ?? const []) {
      if (!categories.containsKey(id)) {
        errors['category_ids'] = ['Unknown category.'];
      }
    }
    for (final attribute in sent['attributes'] as List? ?? const []) {
      final map = attribute as Map<String, dynamic>;
      if (map['variation'] == true && product['type'] != 'variable') {
        errors['attributes'] = ['Only a variable product has variations.'];
      }
      if (map['attribute_id'] case final int id) {
        final known = terms[id];
        if (known == null ||
            (map['term_ids'] as List).any((term) => !known.containsKey(term))) {
          errors['attributes'] = ['Unknown attribute or value.'];
        }
      }
    }
    if (product['type'] == 'simple' &&
        product['price_type'] == 'fixed' &&
        (price is! String || !RegExp(r'^[1-9]\d*$').hasMatch(price))) {
      errors['regular_price'] = ['The price must be greater than zero.'];
    }
    if (sent['image_id'] case final int id when !media.containsKey(id)) {
      errors['image_id'] = ['This image does not exist.'];
    }
    for (final (index, id)
        in (sent['gallery_ids'] as List? ?? const []).indexed) {
      if (!media.containsKey(id)) {
        errors['gallery_ids.$index'] = ['This image does not exist.'];
      }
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
      {...product}
        ..remove('_version')
        ..remove('_publish_when_ready');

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

/// Categories, attributes and variations of [FakeShop], as the plugin
/// manages them.
extension FakeCatalog on FakeShop {
  Map<String, dynamic> addCategory(String name, {int? parent}) {
    final id = ++_taxonomyId;
    return categories[id] = {
      'id': id,
      'name': name,
      'slug': name.toLowerCase(),
      'description': '',
      'parent': parent,
      'image_id': null,
      '_version': 1,
    };
  }

  Map<String, dynamic> addAttribute(String name, List<String> values) {
    final id = ++_taxonomyId;
    terms[id] = {};
    for (final value in values) {
      addTerm(id, value);
    }
    return attributes[id] = {
      'id': id,
      'name': name,
      'slug': name.toLowerCase(),
      'type': 'select',
      'order_by': 'menu_order',
      'has_archives': false,
      '_version': 1,
    };
  }

  Map<String, dynamic> addTerm(int attributeId, String name) {
    final id = ++_taxonomyId;
    return terms[attributeId]![id] = {
      'id': id,
      'name': name,
      'slug': name.toLowerCase(),
      'description': '',
      '_version': 1,
    };
  }

  /// ID of the value [name] of the attribute [attributeId].
  int termId(int attributeId, String name) =>
      terms[attributeId]!.values.firstWhere(
            (term) => term['name'] == name,
          )['id']
          as int;

  Map<String, dynamic> addVariation(
    int productId, {
    required List<Map<String, Object?>> values,
    String? price = '15000',
    String sku = '',
  }) {
    final id = ++_productId;
    final variation = variations[id] = {
      'id': id,
      'parent_id': productId,
      'enabled': true,
      'attributes': values,
      'sku': sku,
      'price_type': price == null ? 'on_request' : 'fixed',
      'regular_price': price,
      'image_id': null,
      'date_created': '2026-12-10T08:00:00Z',
      'date_modified': '2026-12-10T08:00:00Z',
      '_version': 1,
    };
    (products[productId]!['variation_ids'] as List).add(id);
    return variation;
  }

  void _nameAttributes(Map<String, dynamic> product) {
    product['attributes'] = [
      for (final attribute in product['attributes'] as List)
        if ((attribute as Map)['attribute_id'] case final int id)
          {...attribute, 'name': attributes[id]?['name'] ?? ''}
        else
          attribute,
    ];
  }

  static int _bump(Map<String, dynamic> item) =>
      item['_version'] = (item['_version'] as int) + 1;

  static String _tag(String kind, Map<String, dynamic> item) =>
      '"$kind-${item['id']}-${item['_version']}"';

  static http.Response _item(
    String kind,
    Map<String, dynamic> item, [
    int status = 200,
  ]) => http.Response(
    jsonEncode({
      'data': {...item}..remove('_version'),
    }),
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'etag': _tag(kind, item),
    },
  );

  static http.Response _page(List<Map<String, dynamic>> items) =>
      FakeShop._json({
        'data': [
          for (final item in items) {...item}..remove('_version'),
        ],
        'meta': {
          'page': 1,
          'per_page': 100,
          'total': items.length,
          'total_pages': items.isEmpty ? 0 : 1,
        },
      });

  /// Checks `If-Match` of a change; returns the refusal, or null.
  static http.Response? _precondition(
    http.Request request,
    String kind,
    Map<String, dynamic> item,
  ) {
    final ifMatch = request.headers['If-Match'];
    if (ifMatch == null) {
      return FakeShop._error(428, 'precondition_required');
    }
    return ifMatch == _tag(kind, item)
        ? null
        : FakeShop._error(412, 'precondition_failed');
  }

  Iterable<Map<String, dynamic>> get _liveProducts =>
      products.values.where((product) => product['status'] != 'trash');

  http.Response _categories(
    http.Request request,
    String route,
    Map<String, dynamic> body,
  ) {
    String? nameError(Map<String, dynamic> category) {
      final name = (category['name'] as String? ?? '').trim();
      if (name.isEmpty) {
        return 'The name is required.';
      }
      final taken = categories.values.any(
        (other) =>
            other['id'] != category['id'] &&
            other['parent'] == category['parent'] &&
            other['name'] == name,
      );
      return taken ? 'A category with this name already exists here.' : null;
    }

    Map<String, dynamic> counted(Map<String, dynamic> category) => {
      ...category,
      'product_count': _liveProducts
          .where((p) => (p['category_ids'] as List).contains(category['id']))
          .length,
    };

    if (route == '/categories') {
      if (request.method == 'GET') {
        return _page([for (final c in categories.values) counted(c)]);
      }
      final error = nameError({...body, 'id': null});
      if (error != null) {
        return FakeShop._validation({
          'name': [error],
        });
      }
      if (_imageError(body) case final refusal?) {
        return refusal;
      }
      final created =
          addCategory(
              (body['name'] as String).trim(),
              parent: body['parent'] as int?,
            )
            ..['description'] = body['description'] ?? ''
            ..['image_id'] = body['image_id'];
      return _item('category', counted(created), 201);
    }
    final category = categories[int.tryParse(route.split('/').last)];
    if (category == null) {
      return FakeShop._error(404, 'category_not_found');
    }
    if (request.method == 'GET') {
      return _item('category', counted(category));
    }
    if (_precondition(request, 'category', category) case final refusal?) {
      return refusal;
    }
    if (request.method == 'DELETE') {
      final hasChildren = categories.values.any(
        (other) => other['parent'] == category['id'],
      );
      if (counted(category)['product_count'] as int > 0 || hasChildren) {
        return FakeShop._error(409, 'category_not_empty');
      }
      categories.remove(category['id']);
      return http.Response('', 204);
    }
    final error = nameError({...category, ...body});
    if (error != null) {
      return FakeShop._validation({
        'name': [error],
      });
    }
    if (_imageError(body) case final refusal?) {
      return refusal;
    }
    category.addAll(body);
    _bump(category);
    return _item('category', counted(category));
  }

  bool _usesTerm(int attributeId, int? termId) => _liveProducts.any(
    (product) => (product['attributes'] as List).any(
      (attribute) =>
          attribute['attribute_id'] == attributeId &&
          (termId == null || (attribute['term_ids'] as List).contains(termId)),
    ),
  );

  http.Response _attributes(
    http.Request request,
    String route,
    Map<String, dynamic> body,
  ) {
    final parts = route.split('/');
    if (route == '/attributes') {
      if (request.method == 'GET') {
        return _page(attributes.values.toList());
      }
      if ((body['name'] as String? ?? '').trim().isEmpty) {
        return FakeShop._validation({
          'name': ['The name is required.'],
        });
      }
      return _item(
        'attribute',
        addAttribute((body['name'] as String).trim(), const []),
        201,
      );
    }
    final attribute = attributes[int.tryParse(parts[2])];
    if (attribute == null) {
      return FakeShop._error(404, 'attribute_not_found');
    }
    final id = attribute['id'] as int;
    if (parts.length == 3) {
      if (request.method == 'GET') {
        return _item('attribute', attribute);
      }
      if (_precondition(request, 'attribute', attribute) case final refusal?) {
        return refusal;
      }
      if (request.method == 'DELETE') {
        if (_usesTerm(id, null)) {
          return FakeShop._error(409, 'attribute_in_use');
        }
        attributes.remove(id);
        terms.remove(id);
        return http.Response('', 204);
      }
      attribute.addAll(body);
      _bump(attribute);
      return _item('attribute', attribute);
    }
    final values = terms[id]!;
    if (parts.length == 4) {
      if (request.method == 'GET') {
        return _page(values.values.toList());
      }
      final name = (body['name'] as String? ?? '').trim();
      if (name.isEmpty || values.values.any((term) => term['name'] == name)) {
        return FakeShop._validation({
          'name': ['This value already exists.'],
        });
      }
      return _item('term', addTerm(id, name), 201);
    }
    final term = values[int.tryParse(parts[4])];
    if (term == null) {
      return FakeShop._error(404, 'term_not_found');
    }
    if (request.method == 'GET') {
      return _item('term', term);
    }
    if (_precondition(request, 'term', term) case final refusal?) {
      return refusal;
    }
    if (request.method == 'DELETE') {
      if (_usesTerm(id, term['id'] as int)) {
        return FakeShop._error(409, 'term_in_use');
      }
      values.remove(term['id']);
      return http.Response('', 204);
    }
    term.addAll(body);
    _bump(term);
    return _item('term', term);
  }

  /// Whether [variation] matches the variation attributes of its product
  /// and has a valid price.
  bool _isValid(Map<String, dynamic> variation) {
    final product = products[variation['parent_id']]!;
    final price = variation['regular_price'];
    if (variation['price_type'] == 'fixed' &&
        (price is! String || !RegExp(r'^[1-9]\d*$').hasMatch(price))) {
      return false;
    }
    for (final value in variation['attributes'] as List) {
      final parent = (product['attributes'] as List).where(
        (attribute) =>
            attribute['variation'] == true &&
            (value['attribute_id'] != null
                ? attribute['attribute_id'] == value['attribute_id']
                : attribute['name'] == value['name']),
      );
      if (parent.isEmpty) {
        return false;
      }
      final chosen = value['term_id'] ?? value['option'];
      final allowed =
          parent.first['term_ids'] ?? parent.first['options'] as List;
      if (chosen != null && !(allowed as List).contains(chosen)) {
        return false;
      }
    }
    return true;
  }

  bool _hasValidVariation(Map<String, dynamic> product) => variations.values
      .any((v) => v['parent_id'] == product['id'] && _isValid(v));

  Map<String, dynamic> _withValidity(Map<String, dynamic> variation) {
    final valid = _isValid(variation);
    return {
      ...variation,
      'is_valid': valid,
      'reasons': valid ? <String>[] : ['invalid_variation_attributes'],
    };
  }

  http.Response _variations(
    http.Request request,
    String route,
    Map<String, dynamic> body,
  ) {
    final parts = route.split('/');
    final product = products[int.parse(parts[2])];
    if (product == null || product['status'] == 'trash') {
      return FakeShop._error(404, 'product_not_found');
    }
    if (product['type'] != 'variable') {
      return FakeShop._error(422, 'invalid_product_type');
    }
    final productId = product['id'] as int;
    Map<String, List<String>> invalid(Map<String, dynamic> variation) {
      final price = variation['regular_price'];
      return variation['price_type'] == 'fixed' &&
              (price is! String || !RegExp(r'^[1-9]\d*$').hasMatch(price))
          ? {
              'regular_price': ['The price must be greater than zero.'],
            }
          : {};
    }

    if (parts.length == 4) {
      if (request.method == 'GET') {
        return _page([
          for (final v in variations.values)
            if (v['parent_id'] == productId) _withValidity(v),
        ]);
      }
      final errors = invalid(body);
      if (errors.isNotEmpty) {
        return FakeShop._validation(errors);
      }
      if (_imageError(body) case final refusal?) {
        return refusal;
      }
      final created = addVariation(
        productId,
        values: [
          for (final value in body['attributes'] as List? ?? const [])
            Map<String, Object?>.from(value as Map),
        ],
        price: body['price_type'] == 'on_request'
            ? null
            : body['regular_price'] as String?,
        sku: body['sku'] as String? ?? '',
      )..['image_id'] = body['image_id'];
      _publishWhenReady(product);
      return _item('variation', _withValidity(created), 201);
    }
    final variation = variations[int.tryParse(parts[4])];
    if (variation == null || variation['parent_id'] != productId) {
      return FakeShop._error(404, 'variation_not_found');
    }
    if (request.method == 'GET') {
      return _item('variation', _withValidity(variation));
    }
    if (_precondition(request, 'variation', variation) case final refusal?) {
      return refusal;
    }
    if (request.method == 'DELETE') {
      final otherValid = variations.values.any(
        (v) => v['parent_id'] == productId && v != variation && _isValid(v),
      );
      if (product['status'] == 'publish' &&
          _isValid(variation) &&
          !otherValid) {
        return FakeShop._error(409, 'last_variation_protected');
      }
      variations.remove(variation['id']);
      (product['variation_ids'] as List).remove(variation['id']);
      return http.Response('', 204);
    }
    final errors = invalid({...variation, ...body});
    if (errors.isNotEmpty) {
      return FakeShop._validation(errors);
    }
    if (_imageError(body) case final refusal?) {
      return refusal;
    }
    variation.addAll(body);
    if (variation['price_type'] == 'on_request') {
      variation['regular_price'] = null;
    }
    _bump(variation);
    _publishWhenReady(product);
    return _item('variation', _withValidity(variation));
  }

  /// Publishes a new variable product with its first valid variation.
  void _publishWhenReady(Map<String, dynamic> product) {
    if (product['_publish_when_ready'] != true) {
      return;
    }
    if (product['status'] != 'draft') {
      product.remove('_publish_when_ready');
    } else if (_hasValidVariation(product)) {
      product
        ..remove('_publish_when_ready')
        ..['status'] = 'publish'
        ..update('_version', (version) => (version as int) + 1);
    }
  }

  /// Adds an image as if it had been sent earlier.
  Map<String, dynamic> addMedia({String name = 'lamba.jpg', String alt = ''}) {
    final id = ++_mediaId;
    final base = name.replaceAll(RegExp(r'\.\w+$'), '');
    return media[id] = {
      'id': id,
      'url': '$site/wp-content/uploads/$name',
      'thumbnail_url': '$site/wp-content/uploads/$base-150x150.jpg',
      'width': 1200,
      'height': 900,
      'alt_text': alt,
      'mime_type': 'image/jpeg',
      'date_created': '2026-12-10T08:00:00Z',
    };
  }

  /// Refuses an `image_id` that is not an image of the shop.
  http.Response? _imageError(Map<String, dynamic> body) {
    final id = body['image_id'];
    return id is int && !media.containsKey(id)
        ? FakeShop._validation({
            'image_id': ['This image does not exist.'],
          })
        : null;
  }

  /// Whether anything uses the image [id], products in the trash included.
  bool _usesMedia(int id) =>
      products.values.any(
        (p) => p['image_id'] == id || (p['gallery_ids'] as List).contains(id),
      ) ||
      variations.values.any((v) => v['image_id'] == id) ||
      categories.values.any((c) => c['image_id'] == id);

  http.Response _media(http.Request request, String route) {
    if (route == '/media') {
      if (request.method == 'POST') {
        return _upload(request);
      }
      final query = request.url.queryParameters;
      var items = media.values.toList()
        ..sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));
      if (query['include'] case final String include) {
        final ids = include.split(',').map(int.parse).toList();
        if (ids.length > 100) {
          return FakeShop._error(400, 'invalid_request');
        }
        items = [
          for (final item in items)
            if (ids.contains(item['id'])) item,
        ];
      }
      final page = int.parse(query['page'] ?? '1');
      final perPage = int.parse(query['per_page'] ?? '20');
      final total = items.length;
      return FakeShop._json({
        'data': items.skip((page - 1) * perPage).take(perPage).toList(),
        'meta': {
          'page': page,
          'per_page': perPage,
          'total': total,
          'total_pages': total == 0 ? 0 : (total + perPage - 1) ~/ perPage,
        },
      });
    }
    final item = media[int.tryParse(route.split('/').last)];
    if (item == null) {
      return FakeShop._error(404, 'media_not_found');
    }
    if (request.method == 'GET') {
      return FakeShop._json({'data': item});
    }
    if (_usesMedia(item['id'] as int)) {
      return FakeShop._error(409, 'media_in_use');
    }
    media.remove(item['id']);
    return http.Response('', 204);
  }

  /// Reads the `multipart/form-data` upload: the image in `file`, its type
  /// from its first bytes, as the plugin does.
  http.Response _upload(http.Request request) {
    final boundary = RegExp(r'boundary=(.+)$')
        .firstMatch(request.headers['content-type'] ?? '')
        ?.group(1);
    if (boundary == null) {
      return FakeShop._validation({
        'file': ['Send one image in the "file" field.'],
      });
    }
    final text = latin1.decode(request.bodyBytes);
    String? filename;
    List<int>? bytes;
    var altText = '';
    for (final part in text.split('--$boundary')) {
      final headerEnd = part.indexOf('\r\n\r\n');
      if (headerEnd < 0) {
        continue;
      }
      final headers = part.substring(0, headerEnd);
      final content = part.substring(headerEnd + 4, part.length - 2);
      if (headers.contains('name="file"')) {
        filename = RegExp(r'filename="([^"]*)"').firstMatch(headers)?.group(1);
        bytes = latin1.encode(content);
      } else if (headers.contains('name="alt_text"')) {
        altText = utf8.decode(latin1.encode(content));
      }
    }
    if (filename == null || bytes == null) {
      return FakeShop._validation({
        'file': ['Send one image in the "file" field.'],
      });
    }
    uploads.add((filename: filename, size: bytes.length, altText: altText));
    if (bytes.length > maxMediaSize) {
      return FakeShop._error(422, 'media_too_large');
    }
    bool startsWith(List<int> magic, [int offset = 0]) =>
        bytes!.length >= offset + magic.length &&
        [for (var i = 0; i < magic.length; i++) bytes[offset + i] == magic[i]]
            .every((same) => same);
    final type = startsWith([0xFF, 0xD8, 0xFF])
        ? 'image/jpeg'
        : startsWith([0x89, 0x50, 0x4E, 0x47])
        ? 'image/png'
        : startsWith('WEBP'.codeUnits, 8)
        ? 'image/webp'
        : null;
    if (type == null) {
      return FakeShop._error(422, 'media_type_not_allowed');
    }
    final created = addMedia(name: filename, alt: altText)
      ..['mime_type'] = type;
    return http.Response(
      jsonEncode({'data': created}),
      201,
      headers: {
        'content-type': 'application/json; charset=utf-8',
        'location': '$site/wp-json/madacommerce/v1/media/${created['id']}',
      },
    );
  }
}

/// Settings, members and invitations of [FakeShop], as the plugin manages
/// them for Owners.
extension FakeShopAdmin on FakeShop {
  Map<String, dynamic> addMember(
    String name, {
    String? email,
    String role = 'collaborator',
    String status = 'active',
  }) {
    final id = ++_memberId;
    return members[id] = {
      'id': id,
      'email': email ?? '${name.toLowerCase()}@tsena.mg',
      'display_name': name,
      'first_name': '',
      'last_name': '',
      'role': role,
      'status': status,
      '_version': 1,
    };
  }

  Map<String, dynamic> addInvitation(
    String email, {
    String status = 'pending',
    DateTime? created,
  }) {
    final id = ++_invitationId;
    final date = created ?? DateTime.utc(2026, 12, 8);
    return invitations[id] = {
      'id': id,
      'email': email,
      'status': status,
      'date_created': date.toIso8601String(),
      'date_expires': date.add(const Duration(days: 7)).toIso8601String(),
      'invited_by': 7,
      'accepted_by': null,
    };
  }

  http.Response _settings(http.Request request, Map<String, dynamic> body) {
    if (request.method == 'GET') {
      return FakeCatalog._item('settings', {...settings, 'id': 0});
    }
    if (request.method != 'PATCH') {
      return FakeShop._error(404, 'rest_no_route');
    }
    final refused = FakeCatalog._precondition(request, 'settings', {
      ...settings,
      'id': 0,
    });
    if (refused != null) {
      return refused;
    }
    final next = jsonDecode(jsonEncode(settings)) as Map<String, dynamic>;
    final errors = <String, List<String>>{};
    if (body.containsKey('shop_name')) {
      final name = (body['shop_name'] as String? ?? '').trim();
      if (name.isEmpty) {
        errors['shop_name'] = ['The shop name is required.'];
      } else {
        next['shop_name'] = name;
      }
    }
    final channels = body['contact_channels'] as Map<String, dynamic>? ?? {};
    final normalize = <String, (String, String? Function(String))>{
      'whatsapp': (
        'phone',
        (value) {
          final digits = value
              .replaceAll(RegExp(r'[\s.\-()]'), '')
              .replaceFirst(RegExp(r'^(\+|00)'), '');
          return digits.isEmpty || RegExp(r'^[1-9]\d{7,14}$').hasMatch(digits)
              ? digits
              : null;
        },
      ),
      'messenger': (
        'url',
        (value) =>
            value.isEmpty ||
                RegExp(
                  r'^https?://(m\.me|(www\.)?(messenger|facebook)\.com)/\S+$',
                ).hasMatch(value)
            ? value.replaceFirst('http://', 'https://')
            : null,
      ),
    };
    for (final MapEntry(key: channel, value: (field, clean))
        in normalize.entries) {
      final sent = channels[channel] as Map<String, dynamic>? ?? {};
      final current =
          (next['contact_channels'] as Map<String, dynamic>)[channel]
              as Map<String, dynamic>;
      if (sent['enabled'] is bool) {
        current['enabled'] = sent['enabled'];
      }
      final key = 'contact_channels.$channel.$field';
      if (sent.containsKey(field)) {
        final value = clean((sent[field] as String? ?? '').trim());
        if (value == null) {
          errors[key] = ['The $field is not valid.'];
        } else {
          current[field] = value;
        }
      }
      if (current['enabled'] == true &&
          current[field] == '' &&
          !errors.containsKey(key)) {
        errors[key] = ['Fill in this contact before enabling the channel.'];
      }
    }
    if (errors.isNotEmpty) {
      return FakeShop._validation(errors);
    }
    settings
      ..addAll(next)
      ..['_version'] = (settings['_version'] as int) + 1;
    return FakeCatalog._item('settings', {...settings, 'id': 0});
  }

  Iterable<int> get _activeOwners => members.values
      .where((m) => m['role'] == 'owner' && m['status'] == 'active')
      .map((m) => m['id'] as int);

  http.Response _members(
    http.Request request,
    String route,
    Map<String, dynamic> body,
    FakeSession current,
  ) {
    if (route == '/users' && request.method == 'GET') {
      final sorted = members.values.toList()
        ..sort(
          (a, b) => (a['display_name'] as String).compareTo(
            b['display_name'] as String,
          ),
        );
      return FakeCatalog._page(sorted);
    }
    final parts = route.split('/');
    final member = members[int.tryParse(parts.length > 2 ? parts[2] : '')];
    if (member == null) {
      return FakeShop._error(404, 'user_not_found');
    }
    final id = member['id'] as int;
    if (request.method == 'GET' && parts.length == 3) {
      return FakeCatalog._item('member', member);
    }
    final refused = FakeCatalog._precondition(request, 'member', member);
    if (refused != null) {
      return refused;
    }
    final actor = members.values.firstWhere(
      (m) => m['email'] == current.email,
    )['id'];
    if (actor == id) {
      return FakeShop._error(403, 'self_role_change_forbidden');
    }
    final losesOwner =
        _activeOwners.toList().length == 1 && _activeOwners.single == id;
    switch ((request.method, parts.length == 4 ? parts[3] : '')) {
      case ('PATCH', 'role'):
        if (body['role'] != 'owner' && body['role'] != 'collaborator') {
          return FakeShop._validation({
            'role': ['The role must be "owner" or "collaborator".'],
          });
        }
        if (body['role'] != 'owner' && losesOwner) {
          return FakeShop._error(409, 'last_owner_protected');
        }
        member['role'] = body['role'];
      case ('PATCH', 'status'):
        if (body['status'] != 'active' && body['status'] != 'inactive') {
          return FakeShop._validation({
            'status': ['The status must be "active" or "inactive".'],
          });
        }
        if (body['status'] == 'inactive' && losesOwner) {
          return FakeShop._error(409, 'last_owner_protected');
        }
        member['status'] = body['status'];
        if (body['status'] == 'inactive') {
          _endSessionsOf(member['email'] as String, 'account_disabled');
        }
      case ('DELETE', ''):
        if (losesOwner) {
          return FakeShop._error(409, 'last_owner_protected');
        }
        members.remove(id);
        _endSessionsOf(member['email'] as String, 'access_revoked');
        return http.Response('', 204);
      default:
        return FakeShop._error(404, 'rest_no_route');
    }
    FakeCatalog._bump(member);
    return FakeCatalog._item('member', member);
  }

  void _endSessionsOf(String email, String reason) {
    for (final session in sessions.values) {
      if (session.email == email) {
        session.revoked = reason;
      }
    }
  }

  http.Response _invitations(
    http.Request request,
    String route,
    Map<String, dynamic> body,
  ) {
    http.Response sent(Map<String, dynamic> invitation, [int status = 200]) {
      final delivered = !mailFails;
      if (delivered) {
        invitationEmails.add(invitation['email'] as String);
      }
      return FakeShop._json({
        'data': {...invitation, 'email_sent': delivered},
      }, status);
    }

    String? refuse(String email, {int? except}) {
      if (members.values.any((m) => m['email'] == email)) {
        return 'already_member';
      }
      if (invitations.values.any(
        (i) =>
            i['id'] != except &&
            i['email'] == email &&
            i['status'] == 'pending',
      )) {
        return 'invitation_already_active';
      }
      return null;
    }

    if (route == '/invitations') {
      if (request.method == 'GET') {
        return FakeCatalog._page(invitations.values.toList().reversed.toList());
      }
      final email = (body['email'] as String? ?? '').trim().toLowerCase();
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
        return FakeShop._validation({
          'email': ['The email address is not valid.'],
        });
      }
      if (refuse(email) case final code?) {
        return FakeShop._error(409, code);
      }
      final now = DateTime.now().toUtc();
      return sent(addInvitation(email, created: now), 201);
    }
    final parts = route.split('/');
    final invitation = invitations[int.tryParse(parts[2])];
    if (invitation == null) {
      return FakeShop._error(404, 'invitation_not_found');
    }
    if (invitation['status'] == 'accepted' ||
        invitation['status'] == 'cancelled') {
      return FakeShop._error(409, 'invitation_not_pending');
    }
    if (request.method == 'DELETE' && parts.length == 3) {
      invitation['status'] = 'cancelled';
      return http.Response('', 204);
    }
    if (request.method == 'POST' && parts.length == 4 && parts[3] == 'resend') {
      if (refuse(invitation['email'] as String, except: invitation['id'] as int)
          case final code?) {
        return FakeShop._error(409, code);
      }
      final now = DateTime.now().toUtc();
      invitation
        ..['status'] = 'pending'
        ..['date_expires'] = now.add(const Duration(days: 7)).toIso8601String();
      return sent(invitation);
    }
    return FakeShop._error(404, 'rest_no_route');
  }
}
