import 'dart:async';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'auth_api.dart';
import 'credential_store.dart';
import 'member.dart';

/// Errors of `/auth/refresh` that end the session: the member must sign in
/// again. An unknown refresh token answers `authentication_failed`, and a
/// member who lost their role `forbidden`.
const refreshEndingCodes = {
  ...sessionEndedCodes,
  'authentication_failed',
  'forbidden',
};

/// Tokens of the session of this device.
///
/// The access token lives in memory only, the refresh token in the
/// [CredentialStore]. The access token is renewed shortly before it expires,
/// and when the API refuses it. One renewal runs at a time: the requests that
/// need a token meanwhile wait for it. The new refresh token is stored before
/// the new access token is used: the server has already forgotten the old one.
class SessionTokens implements AccessTokens {
  /// Creates the tokens of a session.
  SessionTokens({
    required this._credentials,
    required this._api,
    required this._store,
    required this._onEnded,
    this._onRenewed,
    String? accessToken,
    this._accessExpiresAt,
    DateTime Function()? clock,
  }) : _access = accessToken,
       _clock = clock ?? DateTime.now;

  /// How long before its expiry the access token is renewed, so that the
  /// clocks of the phone and the server may differ a little.
  static const renewalMargin = Duration(minutes: 1);

  final AuthApi _api;
  final CredentialStore _store;
  final void Function(ApiException reason) _onEnded;
  final void Function(Member member)? _onRenewed;
  final DateTime Function() _clock;

  StoredCredentials _credentials;
  String? _access;
  DateTime? _accessExpiresAt;
  Future<bool>? _renewal;
  bool _ended = false;

  /// The credentials of the session, as stored.
  StoredCredentials get credentials => _credentials;

  /// Whether the session ended: signed out, or refused by the server.
  bool get ended => _ended;

  @override
  Future<String?> accessToken() async {
    if (_ended) {
      return null;
    }
    final expiry = _accessExpiresAt;
    if (_access == null ||
        expiry == null ||
        !_clock().isBefore(expiry.subtract(renewalMargin))) {
      if (!await _renew()) {
        return null;
      }
    }
    return _access;
  }

  @override
  Future<bool> renew(String rejected) async {
    if (_ended) {
      return false;
    }
    // Another request renewed it meanwhile.
    if (_access != null && _access != rejected) {
      return true;
    }
    _access = null;
    return _renew();
  }

  @override
  Future<void> sessionEnded(ApiException reason) => _endBy(reason);

  /// Forgets the tokens of this session, which the member closed.
  void end() {
    _ended = true;
    _access = null;
  }

  Future<bool> _renew() => _renewal ??= _refresh().whenComplete(() {
    _renewal = null;
  });

  /// Throws the [ApiException] of a failure that does not end the session,
  /// such as a network failure: the session stays, the request fails.
  Future<bool> _refresh() async {
    final TokenGrant grant;
    try {
      grant = await _api.refresh(_credentials.refreshToken);
    } on ApiException catch (error) {
      if (error.statusCode != null &&
          (error.statusCode == 401 || error.statusCode == 403) &&
          refreshEndingCodes.contains(error.code)) {
        await _endBy(error);
        return false;
      }
      rethrow;
    }

    if (_ended) {
      return false;
    }
    _credentials = _credentials.copyWith(
      refreshToken: grant.refreshToken,
      member: grant.member,
    );
    await _store.save(_credentials);
    _access = grant.accessToken;
    _accessExpiresAt = grant.accessExpiresAt;
    _onRenewed?.call(grant.member);
    return true;
  }

  Future<void> _endBy(ApiException reason) async {
    if (_ended) {
      return;
    }
    end();
    await _store.clear();
    _onEnded(reason);
  }
}
