import '../../data/api/api_client.dart';
import '../../data/api/api_exception.dart';
import '../../data/auth/auth_api.dart';
import '../../data/auth/member.dart';
import '../../data/auth/session_tokens.dart';

/// Connection of the app to the shop of the signed-in member.
class ShopConnection {
  /// Creates the connection.
  const ShopConnection({
    required this.site,
    required this.client,
    required this.auth,
    required this.tokens,
  });

  /// Address of the shop.
  final Uri site;

  /// Client of the API, with the access token of the member.
  final ApiClient client;

  /// Authentication endpoints, with the access token of the member.
  final AuthApi auth;

  /// Tokens of the session of this device.
  final SessionTokens tokens;
}

/// Whether a member is signed in.
sealed class AuthState {
  const AuthState();
}

/// No member is signed in.
class SignedOut extends AuthState {
  /// Creates the state.
  const SignedOut({this.lastSite, this.endedBy});

  /// Address of the last shop, to fill in the sign-in form.
  final Uri? lastSite;

  /// Why the server ended the session, when it did: revoked from another
  /// device, access removed, password changed…
  final ApiException? endedBy;
}

/// A member is signed in.
class SignedIn extends AuthState {
  /// Creates the state.
  const SignedIn(this.member, this.connection);

  /// The member, with their current role.
  final Member member;

  /// Connection to their shop.
  final ShopConnection connection;
}

/// A member is signed in on this device, but their shop could not be reached
/// to open the session.
class ShopUnreachable extends AuthState {
  /// Creates the state.
  const ShopUnreachable(this.member, this.site, this.error);

  /// The member, as known at the last renewal.
  final Member member;

  /// Address of the shop.
  final Uri site;

  /// Why the shop could not be reached.
  final ApiException error;
}
