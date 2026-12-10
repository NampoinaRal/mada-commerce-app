import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'member.dart';

/// What the app keeps between launches to stay signed in.
///
/// The access token is never kept: it lives in memory only.
class StoredCredentials {
  /// Creates the credentials.
  const StoredCredentials({
    required this.site,
    required this.apiRoot,
    required this.refreshToken,
    required this.member,
  });

  /// Reads the credentials, or returns null when they cannot be used.
  static StoredCredentials? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      return null;
    }
    final site = Uri.tryParse(json['site'] as String? ?? '');
    final root = Uri.tryParse(json['api_root'] as String? ?? '');
    final token = json['refresh_token'];
    final member = json['member'];
    if (site == null ||
        root == null ||
        token is! String ||
        token.isEmpty ||
        member is! Map<String, dynamic>) {
      return null;
    }
    try {
      return StoredCredentials(
        site: site,
        apiRoot: root,
        refreshToken: token,
        member: Member.fromJson(member),
      );
    } on FormatException {
      return null;
    }
  }

  /// Address of the shop, as the seller typed it.
  final Uri site;

  /// Root of the REST API of the shop.
  final Uri apiRoot;

  /// Refresh token of the session of this device.
  final String refreshToken;

  /// The member, as known at the last renewal.
  final Member member;

  /// The same credentials with other values.
  StoredCredentials copyWith({String? refreshToken, Member? member}) =>
      StoredCredentials(
        site: site,
        apiRoot: apiRoot,
        refreshToken: refreshToken ?? this.refreshToken,
        member: member ?? this.member,
      );

  /// The credentials, as stored.
  Map<String, dynamic> toJson() => {
    'site': site.toString(),
    'api_root': apiRoot.toString(),
    'refresh_token': refreshToken,
    'member': member.toJson(),
  };
}

/// Keeps the credentials of the signed-in member, and the address of the last
/// shop to fill in the sign-in form.
abstract interface class CredentialStore {
  /// The stored credentials, or null when no member is signed in.
  Future<StoredCredentials?> read();

  /// Stores the credentials, and remembers their shop.
  Future<void> save(StoredCredentials credentials);

  /// Forgets the credentials. The address of the shop is kept.
  Future<void> clear();

  /// Address of the last shop a member signed in to.
  Future<Uri?> lastSite();
}

/// [CredentialStore] in the secure storage of the system: Android Keystore,
/// iOS Keychain.
///
/// The credentials stay on this device: they are not restored to another one
/// from a backup.
class SecureCredentialStore implements CredentialStore {
  /// Creates the store.
  SecureCredentialStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  static const _credentialsKey = 'madacommerce.credentials';
  static const _lastSiteKey = 'madacommerce.last_site';

  final FlutterSecureStorage _storage;

  @override
  Future<StoredCredentials?> read() async {
    final raw = await _storage.read(key: _credentialsKey);
    if (raw == null) {
      return null;
    }
    try {
      return StoredCredentials.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> save(StoredCredentials credentials) async {
    await _storage.write(
      key: _credentialsKey,
      value: jsonEncode(credentials.toJson()),
    );
    await _storage.write(key: _lastSiteKey, value: credentials.site.toString());
  }

  @override
  Future<void> clear() => _storage.delete(key: _credentialsKey);

  @override
  Future<Uri?> lastSite() async {
    final raw = await _storage.read(key: _lastSiteKey);
    return raw == null ? null : Uri.tryParse(raw);
  }
}
