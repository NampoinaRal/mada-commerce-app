import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/data/api/api_root.dart';

void main() {
  group('ApiRoot', () {
    test('builds the routes of a site with pretty permalinks', () {
      final root = ApiRoot(Uri.parse('https://tsena.mg/wp-json'));

      expect(root.usesQueryRoute, isFalse);
      expect(
        root.uri('/products/12'),
        Uri.parse('https://tsena.mg/wp-json/madacommerce/v1/products/12'),
      );
      expect(
        root.uri('products', {'page': '2', 'search': 'lamba mena'}),
        Uri.parse(
          'https://tsena.mg/wp-json/madacommerce/v1/products?page=2&search=lamba+mena',
        ),
      );
      expect(
        root.uri(''),
        Uri.parse('https://tsena.mg/wp-json/madacommerce/v1'),
      );
    });

    test('builds the routes of a site without pretty permalinks', () {
      final root = ApiRoot(Uri.parse('https://tsena.mg/?rest_route=/'));

      expect(root.usesQueryRoute, isTrue);
      final uri = root.uri('/products', {'page': '2'});
      expect(uri.path, '/');
      expect(uri.queryParameters, {
        'rest_route': '/madacommerce/v1/products',
        'page': '2',
      });
    });

    test('uses /wp-json/ by default, also for a site in a folder', () {
      expect(
        ApiRoot.conventional(Uri.parse('https://tsena.mg/shop')).root,
        Uri.parse('https://tsena.mg/shop/wp-json/'),
      );
    });
  });
}
