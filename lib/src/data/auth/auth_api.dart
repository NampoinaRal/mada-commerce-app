import '../api/api_client.dart';
import 'member.dart';

/// Kind of device sent when signing in, shown in the list of sessions.
enum DeviceType {
  /// Android phone or tablet.
  android,

  /// iPhone or iPad.
  ios,

  /// Any other device.
  other,
}

/// Tokens given by signing in or renewing.
class TokenGrant {
  /// Creates the grant.
  const TokenGrant({
    required this.accessToken,
    required this.accessExpiresAt,
    required this.refreshToken,
    required this.refreshExpiresAt,
    required this.member,
  });

  /// Reads the answer of `/auth/login` or `/auth/refresh`, received at [now].
  factory TokenGrant.fromJson(Map<String, dynamic> json, DateTime now) {
    final access = json['access_token'];
    final refresh = json['refresh_token'];
    final user = json['user'];
    if (access is! String ||
        access.isEmpty ||
        refresh is! String ||
        refresh.isEmpty ||
        user is! Map<String, dynamic>) {
      throw const FormatException('Invalid token answer.');
    }

    int seconds(String key) => json[key] is int ? json[key] as int : 0;

    return TokenGrant(
      accessToken: access,
      accessExpiresAt: now.add(Duration(seconds: seconds('expires_in'))),
      refreshToken: refresh,
      refreshExpiresAt: now.add(
        Duration(seconds: seconds('refresh_expires_in')),
      ),
      member: Member.fromJson(user),
    );
  }

  /// Access token, kept in memory only.
  final String accessToken;

  /// When the access token expires, by the clock of the device.
  final DateTime accessExpiresAt;

  /// Refresh token, kept in the secure storage of the system.
  final String refreshToken;

  /// When the refresh token expires.
  final DateTime refreshExpiresAt;

  /// The signed-in member, with their current role.
  final Member member;
}

/// A session of the member: one per device where they signed in.
class MobileSession {
  /// Creates the session.
  const MobileSession({
    required this.id,
    required this.deviceType,
    required this.deviceName,
    required this.createdAt,
    required this.lastActivityAt,
    required this.expiresAt,
    required this.isCurrent,
  });

  /// Reads a session of `GET /auth/sessions`.
  factory MobileSession.fromJson(Map<String, dynamic> json) {
    DateTime? date(String key) =>
        json[key] is String ? DateTime.tryParse(json[key] as String) : null;
    final id = json['id'];
    final created = date('created_at');
    if (id is! String || created == null) {
      throw const FormatException('Invalid session.');
    }

    return MobileSession(
      id: id,
      deviceType:
          DeviceType.values.asNameMap()[json['device_type']] ??
          DeviceType.other,
      deviceName: json['device_name'] is String
          ? json['device_name'] as String
          : '',
      createdAt: created,
      lastActivityAt: date('last_activity_at') ?? created,
      expiresAt: date('expires_at'),
      isCurrent: json['is_current'] == true,
    );
  }

  /// Session ID.
  final String id;

  /// Kind of device.
  final DeviceType deviceType;

  /// Name of the device, such as "Samsung SM-A515F". May be empty.
  final String deviceName;

  /// When the member signed in on this device.
  final DateTime createdAt;

  /// Last use, recorded at most every 5 minutes.
  final DateTime lastActivityAt;

  /// When the session ends unless it is used again.
  final DateTime? expiresAt;

  /// Whether this is the session of this device.
  final bool isCurrent;
}

/// Authentication endpoints of the MadaCommerce API.
class AuthApi {
  /// Creates the endpoints, with a client that sends the access token of the
  /// member for the requests that need it.
  AuthApi(this._client, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final ApiClient _client;
  final DateTime Function() _clock;

  /// Signs in on this device, which opens a new session.
  Future<TokenGrant> login({
    required String email,
    required String password,
    required DeviceType deviceType,
    required String deviceName,
  }) async {
    final grant = await _client.post(
      '/auth/login',
      authenticated: false,
      body: {
        'email': email,
        'password': password,
        'device_type': deviceType.name,
        'device_name': deviceName.length > 100
            ? deviceName.substring(0, 100)
            : deviceName,
      },
      parse: (json) => TokenGrant.fromJson(json, _clock()),
    );
    return grant.data;
  }

  /// Replaces both tokens. The refresh token sent can no longer be used.
  Future<TokenGrant> refresh(String refreshToken) async {
    final grant = await _client.post(
      '/auth/refresh',
      authenticated: false,
      body: {'refresh_token': refreshToken},
      parse: (json) => TokenGrant.fromJson(json, _clock()),
    );
    return grant.data;
  }

  /// Closes the session of this device.
  Future<void> logout() => _client.postWithoutContent('/auth/logout');

  /// The open sessions of the member, the most recently used first.
  Future<List<MobileSession>> sessions() =>
      _client.getAll('/auth/sessions', parse: MobileSession.fromJson);

  /// Closes a session of the member on another device.
  Future<void> revokeSession(String id) =>
      _client.delete('/auth/sessions/${Uri.encodeComponent(id)}');

  /// Closes every session of the member except this one.
  Future<void> revokeOtherSessions() =>
      _client.postWithoutContent('/auth/sessions/revoke-others');
}
