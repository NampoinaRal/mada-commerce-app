import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../data/api/api_client.dart';
import '../../data/api/api_discovery.dart';
import '../../data/api/api_exception.dart';
import '../../data/api/api_root.dart';
import '../../data/api/site_address.dart';
import '../../data/auth/auth_api.dart';
import '../../data/auth/credential_store.dart';
import '../../data/auth/device.dart';
import '../../data/auth/session_tokens.dart';
import '../providers.dart';
import 'auth_state.dart';

/// Where the credentials are kept.
final credentialStoreProvider = Provider<CredentialStore>(
  (ref) => SecureCredentialStore(),
);

/// This device, as described to the server when signing in.
final deviceProvider = FutureProvider<DeviceDescription>(
  (ref) => describeDevice(),
);

/// Clock of the app.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Whether HTTP is accepted for a shop on the development computer.
final allowDevelopmentHostsProvider = Provider<bool>((ref) => kDebugMode);

/// The signed-in member and the connection to their shop.
final authControllerProvider = AsyncNotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// Client of the API of the signed-in member's shop.
///
/// Only read by the screens shown to a signed-in member.
final apiClientProvider = Provider<ApiClient>((ref) {
  final state = ref.watch(authControllerProvider).value;
  if (state is! SignedIn) {
    throw StateError('No member is signed in.');
  }
  return state.connection.client;
});

/// Signs members in and out, and keeps their session open.
///
/// At launch, the session stored on this device is opened again by renewing
/// its tokens: this also gives the current role of the member.
class AuthController extends AsyncNotifier<AuthState> {
  CredentialStore get _store => ref.read(credentialStoreProvider);
  http.Client get _http => ref.read(httpClientProvider);
  DateTime Function() get _clock => ref.read(clockProvider);

  @override
  Future<AuthState> build() async {
    final credentials = await _store.read();
    if (credentials == null) {
      return SignedOut(lastSite: await _store.lastSite());
    }
    return _open(credentials);
  }

  /// Opens the stored session again, after the shop could not be reached.
  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(build);
  }

  /// Signs in to the shop at [address] (as typed) with an email and a password.
  ///
  /// Throws a [SiteAddressException] for an address that cannot be used, an
  /// [ApiDiscoveryException] when it is not a MadaCommerce shop, and an
  /// [ApiException] when the shop refuses or cannot be reached.
  Future<void> signIn({
    required String address,
    required String email,
    required String password,
  }) async {
    final site = parseSiteAddress(
      address,
      allowDevelopmentHosts: ref.read(allowDevelopmentHostsProvider),
    );
    final root = await discoverApiRoot(_http, site);
    final device = await ref.read(deviceProvider.future);

    final grant =
        await AuthApi(
          ApiClient(root: root, httpClient: _http),
          clock: _clock,
        ).login(
          email: email.trim(),
          password: password,
          deviceType: device.type,
          deviceName: device.name,
        );

    final credentials = StoredCredentials(
      site: site,
      apiRoot: root.root,
      refreshToken: grant.refreshToken,
      member: grant.member,
    );
    await _store.save(credentials);
    state = AsyncData(SignedIn(grant.member, _connect(credentials, grant)));
  }

  /// Signs out on this device: the session is closed on the shop, and its
  /// tokens are forgotten.
  ///
  /// When the shop cannot be reached, the [ApiException] is thrown and nothing
  /// changes, unless [evenOffline] is true: the tokens are then forgotten on
  /// this device, and the session stays open on the shop until it expires or
  /// is closed from another device.
  Future<void> signOut({bool evenOffline = false}) async {
    final current = state.value;
    final connection = current is SignedIn ? current.connection : null;
    if (connection != null) {
      try {
        await connection.auth.logout();
      } on ApiException catch (error) {
        // A session the server no longer knows is closed already.
        if (error.statusCode == null || error.statusCode! >= 500) {
          if (!evenOffline) {
            rethrow;
          }
        }
      }
      connection.tokens.end();
    }

    await _store.clear();
    state = AsyncData(SignedOut(lastSite: await _store.lastSite()));
  }

  Future<AuthState> _open(StoredCredentials credentials) async {
    _endedBy = null;
    final tokens = _tokens(credentials);
    try {
      // Renews the tokens, which also gives the current role.
      if (await tokens.accessToken() == null) {
        return SignedOut(lastSite: credentials.site, endedBy: _endedBy);
      }
    } on ApiException catch (error) {
      return ShopUnreachable(credentials.member, credentials.site, error);
    }
    return SignedIn(
      tokens.credentials.member,
      _connection(credentials, tokens),
    );
  }

  /// Why the server ended the session being opened.
  ApiException? _endedBy;

  SessionTokens _tokens(StoredCredentials credentials, {TokenGrant? grant}) {
    final root = ApiRoot(credentials.apiRoot);
    late final SessionTokens tokens;
    tokens = SessionTokens(
      credentials: credentials,
      api: AuthApi(
        ApiClient(root: root, httpClient: _http),
        clock: _clock,
      ),
      store: _store,
      accessToken: grant?.accessToken,
      accessExpiresAt: grant?.accessExpiresAt,
      clock: _clock,
      onEnded: (reason) {
        _endedBy = reason;
        // While the session opens, build() gives the state.
        if (state.value is SignedIn) {
          state = AsyncData(
            SignedOut(lastSite: credentials.site, endedBy: reason),
          );
        }
      },
      onRenewed: (member) {
        final current = state.value;
        if (current is SignedIn && current.connection.tokens == tokens) {
          state = AsyncData(SignedIn(member, current.connection));
        }
      },
    );
    return tokens;
  }

  ShopConnection _connect(StoredCredentials credentials, TokenGrant grant) =>
      _connection(credentials, _tokens(credentials, grant: grant));

  ShopConnection _connection(
    StoredCredentials credentials,
    SessionTokens tokens,
  ) {
    final client = ApiClient(
      root: ApiRoot(credentials.apiRoot),
      httpClient: _http,
      tokens: tokens,
    );
    return ShopConnection(
      site: credentials.site,
      client: client,
      auth: AuthApi(client, clock: _clock),
      tokens: tokens,
    );
  }
}
