/// Why an address typed by the seller cannot be used.
enum SiteAddressProblem {
  /// Nothing was typed.
  empty,

  /// The text is not a web address.
  invalid,

  /// The address is not secured with HTTPS.
  insecure,
}

/// Thrown when a site address cannot be used.
class SiteAddressException implements Exception {
  /// Creates the exception.
  const SiteAddressException(this.problem);

  /// Why the address cannot be used.
  final SiteAddressProblem problem;

  @override
  String toString() => 'SiteAddressException(${problem.name})';
}

/// Hosts of a computer used for development: the computer itself, and the
/// computer as the Android emulator sees it.
const _developmentHosts = {'localhost', '127.0.0.1', '10.0.2.2'};

/// Reads the address of a shop typed by the seller, such as `tsena.mg` or
/// `https://www.tsena.mg/`.
///
/// The address gets `https://` when it has no scheme. Tokens never travel in
/// clear: `http://` is refused, except for a development computer when
/// [allowDevelopmentHosts] is true (debug builds only).
///
/// Returns the address of the site, without query, fragment or trailing
/// slash. Throws a [SiteAddressException] otherwise.
Uri parseSiteAddress(String input, {bool allowDevelopmentHosts = false}) {
  final text = input.trim();
  if (text.isEmpty) {
    throw const SiteAddressException(SiteAddressProblem.empty);
  }

  final withScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(text)
      ? text
      : 'https://$text';

  final Uri uri;
  try {
    uri = Uri.parse(withScheme);
  } on FormatException {
    throw const SiteAddressException(SiteAddressProblem.invalid);
  }

  final host = uri.host.toLowerCase();
  final validHost =
      host == 'localhost' ||
      RegExp(
        r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$',
      ).hasMatch(host);
  if (!validHost ||
      uri.userInfo.isNotEmpty ||
      !{'http', 'https'}.contains(uri.scheme)) {
    throw const SiteAddressException(SiteAddressProblem.invalid);
  }

  if (uri.scheme == 'http' &&
      !(allowDevelopmentHosts && _developmentHosts.contains(host))) {
    throw const SiteAddressException(SiteAddressProblem.insecure);
  }

  final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
  return Uri(
    scheme: uri.scheme,
    host: host,
    port: uri.hasPort ? uri.port : null,
    path: path,
  );
}
