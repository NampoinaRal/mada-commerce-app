import '../../l10n/app_localizations.dart';
import '../data/api/api_exception.dart';

/// Message shown to the member for a failed request.
///
/// The app explains the common failures in its own language. The message of
/// the API is shown for the others: it is written for the member, in the
/// language of their WordPress account.
String apiErrorMessage(AppLocalizations l10n, ApiException error) {
  switch (error.code) {
    case ApiException.networkError:
      return l10n.errorNetwork;
    case ApiException.timeout:
      return l10n.errorTimeout;
    case ApiException.unexpectedResponse:
      return l10n.errorUnexpected;
    case 'rate_limited':
      final seconds = error.retryAfter?.inSeconds ?? 60;
      return l10n.errorRateLimited(((seconds + 59) ~/ 60).clamp(1, 1440));
    case 'configuration_error':
      return l10n.errorConfiguration;
    case 'media_in_use':
      return l10n.errorMediaInUse;
    case 'media_too_large':
      return l10n.errorMediaTooLarge;
    case 'media_type_not_allowed':
      return l10n.errorMediaType;
    case 'last_owner_protected':
      return l10n.errorLastOwner;
    case 'self_role_change_forbidden':
      return l10n.errorSelfChange;
    case 'already_member':
      return l10n.errorAlreadyMember;
    case 'invitation_already_active':
      return l10n.errorInvitationActive;
    case 'invitation_not_pending':
      return l10n.errorInvitationClosed;
  }

  if (error.isConflict) {
    return l10n.errorConflict;
  }
  if (error.message.isNotEmpty && (error.statusCode ?? 500) < 500) {
    return error.message;
  }

  return switch (error.statusCode) {
    403 => l10n.errorForbidden,
    404 => l10n.errorNotFound,
    422 => l10n.errorValidation,
    final int status when status >= 500 => l10n.errorServer,
    _ => l10n.errorUnknown,
  };
}
