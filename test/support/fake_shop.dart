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
