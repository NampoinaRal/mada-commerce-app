import '../../../l10n/app_localizations.dart';
import '../../data/api/api_discovery.dart';
import '../../data/api/api_exception.dart';
import '../../data/api/site_address.dart';
import '../error_messages.dart';

/// Message shown when signing in fails.
String signInErrorMessage(AppLocalizations l10n, Object error) {
  return switch (error) {
    SiteAddressException(problem: SiteAddressProblem.insecure) =>
      l10n.signInAddressInsecure,
    SiteAddressException() => l10n.signInAddressInvalid,
    ApiDiscoveryException(problem: ApiDiscoveryProblem.pluginMissing) =>
      l10n.signInPluginMissing,
    ApiDiscoveryException() => l10n.signInNotWordPress,
    // The same message for an unknown address and a wrong password.
    ApiException(code: 'authentication_failed') => l10n.signInFailed,
    ApiException(code: 'forbidden') => l10n.signInNotMember,
    ApiException(code: 'account_disabled') => l10n.signInDisabled,
    final ApiException api => apiErrorMessage(l10n, api),
    _ => l10n.errorUnknown,
  };
}

/// Message telling why the server ended the session.
String sessionEndedMessage(AppLocalizations l10n, ApiException reason) {
  return switch (reason.code) {
    'access_revoked' || 'forbidden' => l10n.sessionAccessRevoked,
    'account_disabled' => l10n.sessionDisabled,
    'refresh_token_reused' => l10n.sessionReused,
    _ => l10n.sessionEnded,
  };
}
