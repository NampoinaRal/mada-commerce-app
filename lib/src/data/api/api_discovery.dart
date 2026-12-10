import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:http/http.dart' as http;

import 'api_exception.dart';
import 'api_root.dart';

/// Why the MadaCommerce API of a site cannot be used.
enum ApiDiscoveryProblem {
  /// The site does not look like a WordPress site with its REST API.
  notWordPress,

  /// The site is a WordPress site without the MadaCommerce plugin, or with the
  /// plugin inactive.
  pluginMissing,
}

/// Thrown when the address does not lead to a MadaCommerce shop.
class ApiDiscoveryException implements Exception {
  /// Creates the exception.
  const ApiDiscoveryException(this.problem);

  /// Why the API cannot be used.
  final ApiDiscoveryProblem problem;

  @override
  String toString() => 'ApiDiscoveryException(${problem.name})';
}

/// Relation of the `Link` header WordPress gives to its REST API root.
const _apiRelation = 'https://api.w.org/';

/// Finds the MadaCommerce API of the site at [site], as given by
/// `parseSiteAddress()`.
///
/// WordPress announces the root of its API in a `Link` header of its pages,
/// which also tells whether the site uses pretty permalinks. Without it, the
/// usual `/wp-json/` root is tried. The root is then checked: the MadaCommerce
/// namespace must answer.
///
/// An announced root is kept on the scheme of [site]: a site reached through
/// HTTPS behind a proxy may announce `http://`.
///
/// Throws an [ApiDiscoveryException] when the site is not a MadaCommerce shop,
/// and an [ApiException] when it cannot be reached.
Future<ApiRoot> discoverApiRoot(
  http.Client client,
  Uri site, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  Future<http.Response> send(String method, Uri uri) async {
    try {
      final request = http.Request(method, uri)
        ..headers['Accept'] = 'application/json';
      return await http.Response.fromStream(
        await client.send(request).timeout(timeout),
      ).timeout(timeout);
    } on TimeoutException {
      throw const ApiException(code: ApiException.timeout);
    } on SocketException {
      throw const ApiException(code: ApiException.networkError);
    } on http.ClientException {
      throw const ApiException(code: ApiException.networkError);
    }
  }

  Uri? announced;
  for (final method in ['HEAD', 'GET']) {
    announced = apiRootFromLink(
      (await send(method, site.replace(path: '${site.path}/'))).headers['link'],
    );
    if (announced != null) {
      break;
    }
  }

  final root = announced == null
      ? ApiRoot.conventional(site)
      : ApiRoot(announced.replace(scheme: site.scheme));

  final index = await send('GET', root.uri(''));
  Object? body;
  try {
    body = jsonDecode(utf8.decode(index.bodyBytes));
  } on FormatException {
    body = null;
  }

  if (index.statusCode == 200 &&
      body is Map<String, dynamic> &&
      body['namespace'] == apiNamespace) {
    return root;
  }
  // WordPress answers, but no route of the namespace exists.
  if (body is Map<String, dynamic> && body['code'] == 'rest_no_route') {
    throw const ApiDiscoveryException(ApiDiscoveryProblem.pluginMissing);
  }
  throw const ApiDiscoveryException(ApiDiscoveryProblem.notWordPress);
}

/// The REST API root announced in a `Link` header, if any.
Uri? apiRootFromLink(String? header) {
  if (header == null) {
    return null;
  }
  // The http package joins repeated headers with commas.
  final links = RegExp(r'<([^>]*)>([^,]*)').allMatches(header);
  for (final link in links) {
    final relation = RegExp(r'rel="?([^";]+)"?').firstMatch(link.group(2)!);
    if (relation?.group(1)?.trim() == _apiRelation) {
      return Uri.tryParse(link.group(1)!);
    }
  }
  return null;
}
