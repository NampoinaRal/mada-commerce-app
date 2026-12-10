/// Namespace of the MadaCommerce API.
const apiNamespace = 'madacommerce/v1';

/// Root of the WordPress REST API of a shop, and the addresses of the
/// MadaCommerce routes under it.
///
/// WordPress serves its API at `/wp-json/` with pretty permalinks, and at
/// `/?rest_route=/` without them: both are supported.
class ApiRoot {
  /// Creates the root from the address WordPress gives for its API, such as
  /// `https://tsena.mg/wp-json/` or `https://tsena.mg/?rest_route=/`.
  ApiRoot(Uri root) : root = _normalize(root);

  /// The root conventionally used by a site with pretty permalinks.
  factory ApiRoot.conventional(Uri site) =>
      ApiRoot(site.replace(path: '${site.path}/wp-json/'));

  /// Address of the REST API root.
  final Uri root;

  static Uri _normalize(Uri root) {
    if (root.queryParameters.containsKey('rest_route')) {
      return root.replace(queryParameters: {'rest_route': '/'});
    }
    final path = root.path.endsWith('/') ? root.path : '${root.path}/';
    return root.replace(path: path, query: null);
  }

  /// Whether the site serves the API through the `rest_route` parameter.
  bool get usesQueryRoute => root.queryParameters.containsKey('rest_route');

  /// Address of a MadaCommerce route, such as `/products/12`, with its query
  /// parameters.
  Uri uri(String route, [Map<String, String> query = const {}]) {
    final path = route.isEmpty || route.startsWith('/') ? route : '/$route';
    if (usesQueryRoute) {
      return root.replace(
        queryParameters: {'rest_route': '/$apiNamespace$path', ...query},
      );
    }
    return root.replace(
      path: '${root.path}$apiNamespace$path',
      queryParameters: query.isEmpty ? null : query,
    );
  }

  @override
  bool operator ==(Object other) => other is ApiRoot && other.root == root;

  @override
  int get hashCode => root.hashCode;

  @override
  String toString() => 'ApiRoot($root)';
}
