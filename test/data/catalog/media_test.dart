import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/data/api/api_client.dart';
import 'package:madacommerce/src/data/api/api_exception.dart';
import 'package:madacommerce/src/data/api/api_root.dart';
import 'package:madacommerce/src/data/catalog/attribute.dart';
import 'package:madacommerce/src/data/catalog/category.dart';
import 'package:madacommerce/src/data/catalog/media.dart';
import 'package:madacommerce/src/data/catalog/product.dart';
import 'package:madacommerce/src/data/catalog/variation.dart';

import '../../support/fake_shop.dart';

void main() {
  group('Media', () {
    test('reads an image of the API', () {
      final media = Media.fromJson({
        'id': 51,
        'url': 'https://tsena.mg/wp-content/uploads/lamba.jpg',
        'thumbnail_url':
            'https://tsena.mg/wp-content/uploads/lamba-150x150.jpg',
        'width': 1200,
        'height': 900,
        'alt_text': 'Lamba mena',
        'mime_type': 'image/jpeg',
        'date_created': '2026-12-10T08:00:00Z',
      });

      expect(media.id, 51);
      expect(media.preview.toString(), endsWith('lamba-150x150.jpg'));
      expect(media.url.toString(), endsWith('lamba.jpg'));
      expect((media.width, media.height), (1200, 900));
      expect(media.altText, 'Lamba mena');
    });

    test('is shown at full size when it has no thumbnail', () {
      final media = Media.fromJson({
        'id': 51,
        'url': 'https://tsena.mg/wp-content/uploads/lamba.png',
        'thumbnail_url': null,
      });

      expect(media.preview.toString(), endsWith('lamba.png'));
    });
  });

  group('MediaApi', () {
    late FakeShop shop;
    late MediaApi api;

    setUp(() {
      shop = FakeShop();
      final session = shop.openSession();
      api = MediaApi(
        ApiClient(
          root: ApiRoot(Uri.parse('${shop.site}/wp-json/')),
          httpClient: shop.client,
          tokens: _Tokens(session.access),
        ),
      );
    });

    test('reads images by their IDs, 100 at most per request', () async {
      final ids = [for (var i = 0; i < 150; i++) shop.addMedia()['id'] as int];
      shop.requests.clear();

      final found = await api.byIds([...ids, ids.first, 9999]);

      expect(found.map((media) => media.id).toSet(), ids.toSet());
      expect(shop.requests, [
        'GET /wp-json/madacommerce/v1/media',
        'GET /wp-json/madacommerce/v1/media',
      ]);
    });

    test('sends an image with its name and description', () async {
      final media = await api.upload(
        [0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3],
        filename: 'satroka.jpg',
        altText: ' Satroka ',
      );

      expect(media.mimeType, 'image/jpeg');
      expect(shop.media, contains(media.id));
      expect(shop.uploads.single, (
        filename: 'satroka.jpg',
        size: 7,
        altText: 'Satroka',
      ));
    });
  });

  group('ProductFields', () {
    const fields = ProductFields(
      name: 'Lamba',
      regularPrice: '15000',
      imageId: 51,
      galleryIds: [53, 52],
    );

    test('a new product sends its images, the gallery in its order', () {
      expect(fields.creation(), containsPair('image_id', 51));
      expect(fields.creation(), containsPair('gallery_ids', [53, 52]));
    });

    test('removing the main image sends null', () {
      expect(fields.copyWith(imageId: null).changesFrom(fields), {
        'image_id': null,
      });
      expect(fields.copyWith(name: 'Lamba mena').imageId, 51);
    });

    test('a new order of the gallery is a change', () {
      expect(fields.copyWith(galleryIds: [52, 53]).changesFrom(fields), {
        'gallery_ids': [52, 53],
      });
    });

    test('reads the images of a product', () {
      final product = Product.fromJson({
        'id': 1,
        'type': 'simple',
        'status': 'publish',
        'name': 'Lamba',
        'image_id': 51,
        'gallery_ids': [53, 52],
      });
      expect(ProductFields.of(product).imageId, 51);
      expect(ProductFields.of(product).galleryIds, [53, 52]);
    });
  });

  group('VariationFields', () {
    const attributes = [
      GlobalProductAttribute(
        attributeId: 3,
        name: 'Size',
        termIds: [4],
        variation: true,
      ),
    ];

    test('sends the image of a new variation, when it has one', () {
      const fields = VariationFields(values: {0: 4}, regularPrice: '15000');
      expect(fields.creation(attributes), isNot(contains('image_id')));
      expect(
        fields.copyWith(imageId: 51).creation(attributes),
        containsPair('image_id', 51),
      );
    });

    test('sends a changed or removed image', () {
      final variation = Variation.fromJson({
        'id': 9,
        'parent_id': 1,
        'attributes': [
          {'attribute_id': 3, 'term_id': 4},
        ],
        'price_type': 'fixed',
        'regular_price': '15000',
        'image_id': 51,
      });
      final before = VariationFields.of(variation, attributes);

      expect(before.imageId, 51);
      expect(before.copyWith(imageId: 52).changesFrom(before, attributes), {
        'image_id': 52,
      });
      expect(before.copyWith(imageId: null).changesFrom(before, attributes), {
        'image_id': null,
      });
    });
  });

  test('a category reads its image', () {
    expect(
      Category.fromJson({'id': 4, 'name': 'Lamba', 'image_id': 51}).imageId,
      51,
    );
    expect(
      Category.fromJson({'id': 4, 'name': 'Lamba', 'image_id': null}).imageId,
      isNull,
    );
  });
}

class _Tokens implements AccessTokens {
  _Tokens(this.token);

  final String token;

  @override
  Future<String?> accessToken() async => token;

  @override
  Future<bool> renew(String rejected) async => false;

  @override
  Future<void> sessionEnded(ApiException reason) async {}
}
