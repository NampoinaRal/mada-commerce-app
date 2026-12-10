import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/application/auth/auth_controller.dart';
import 'package:madacommerce/src/application/catalog/media_controller.dart';
import 'package:madacommerce/src/application/providers.dart';
import 'package:madacommerce/src/data/api/api_exception.dart';
import 'package:madacommerce/src/data/catalog/photo_picker.dart';

import '../support/fake_shop.dart';

Matcher apiError(String code) =>
    throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

/// The first bytes of a JPEG file, enough for the shop to read its type.
const jpeg = [0xFF, 0xD8, 0xFF, 0xE0, 0, 16, 74, 70, 73, 70];

void main() {
  late FakeShop shop;

  Future<ProviderContainer> signedIn() async {
    final container = ProviderContainer(
      overrides: [
        httpClientProvider.overrideWithValue(shop.client),
        credentialStoreProvider.overrideWithValue(
          MemoryCredentialStore(shop.credentialsOf(shop.openSession())),
        ),
        allowDevelopmentHostsProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    return container;
  }

  /// Lets the cache read the images asked meanwhile.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() => shop = FakeShop());

  group('known images', () {
    test('asked together are read in one request', () async {
      final a = shop.addMedia(name: 'a.jpg')['id'] as int;
      final b = shop.addMedia(name: 'b.jpg')['id'] as int;
      final c = await signedIn();
      c.listen(knownMediaProvider, (_, _) {});
      shop.requests.clear();

      final cache = c.read(knownMediaProvider.notifier)
        ..request(a)
        ..request(b)
        ..request(a)
        ..request(9999);
      await settle();
      await settle();

      expect(shop.requests, ['GET /wp-json/madacommerce/v1/media']);
      final known = c.read(knownMediaProvider);
      expect(known[a]!.url.toString(), endsWith('a.jpg'));
      expect(known[b]!.url.toString(), endsWith('b.jpg'));
      // The shop does not show it: known as missing, not asked again.
      expect(known.containsKey(9999), isTrue);
      expect(known[9999], isNull);

      cache.request(a);
      await settle();
      expect(shop.requests, hasLength(1));
    });

    test('an image that could not be read is asked again later', () async {
      final a = shop.addMedia()['id'] as int;
      final c = await signedIn();
      c.listen(knownMediaProvider, (_, _) {});
      shop.offline = true;

      c.read(knownMediaProvider.notifier).request(a);
      await settle();
      await settle();
      expect(c.read(knownMediaProvider)[a], isNull);

      shop.offline = false;
      c.read(knownMediaProvider.notifier)
        ..retryMissing()
        ..request(a);
      await settle();
      await settle();
      expect(c.read(knownMediaProvider)[a], isNotNull);
    });

    test('a photo sent is known at once', () async {
      final c = await signedIn();
      c.listen(knownMediaProvider, (_, _) {});

      final media = await c
          .read(knownMediaProvider.notifier)
          .upload(const PickedPhoto(bytes: jpeg, name: 'lamba.jpg'));

      expect(c.read(knownMediaProvider)[media.id], same(media));
      expect(shop.uploads.single.filename, 'lamba.jpg');
    });

    test('a file that is not an image is refused', () async {
      final c = await signedIn();
      c.listen(knownMediaProvider, (_, _) {});

      await expectLater(
        c
            .read(knownMediaProvider.notifier)
            .upload(const PickedPhoto(bytes: [1, 2, 3], name: 'notes.txt')),
        apiError('media_type_not_allowed'),
      );
    });
  });

  group('library', () {
    test('loads the images page after page, the newest first', () async {
      for (var i = 0; i < 35; i++) {
        shop.addMedia(name: 'photo$i.jpg');
      }
      final c = await signedIn();
      c.listen(mediaLibraryProvider, (_, _) {});

      final first = await c.read(mediaLibraryProvider.future);
      expect(first.items, hasLength(30));
      expect(first.total, 35);
      expect(first.items.first.url.toString(), endsWith('photo34.jpg'));
      expect(first.hasMore, isTrue);

      await c.read(mediaLibraryProvider.notifier).loadMore();
      final all = c.read(mediaLibraryProvider).value!;
      expect(all.items, hasLength(35));
      expect(all.hasMore, isFalse);
    });

    test('deletes an image nothing uses, and refuses one in use', () async {
      final free = shop.addMedia()['id'] as int;
      final used = shop.addMedia()['id'] as int;
      shop.addProduct()['gallery_ids'] = [used];
      final c = await signedIn();
      c.listen(mediaLibraryProvider, (_, _) {});
      c.listen(knownMediaProvider, (_, _) {});
      await c.read(mediaLibraryProvider.future);

      await c.read(mediaLibraryProvider.notifier).delete(free);
      expect(shop.media.containsKey(free), isFalse);
      expect(c.read(mediaLibraryProvider).value!.items.map((m) => m.id), [
        used,
      ]);
      expect(c.read(knownMediaProvider).containsKey(free), isFalse);

      await expectLater(
        c.read(mediaLibraryProvider.notifier).delete(used),
        apiError('media_in_use'),
      );
      expect(shop.media.containsKey(used), isTrue);
    });

    test('shows a photo just sent', () async {
      final c = await signedIn();
      c.listen(mediaLibraryProvider, (_, _) {});
      expect((await c.read(mediaLibraryProvider.future)).items, isEmpty);

      final media = await c
          .read(knownMediaProvider.notifier)
          .upload(const PickedPhoto(bytes: jpeg, name: 'lamba.jpg'));

      expect(
        (await c.read(mediaLibraryProvider.future)).items.single.id,
        media.id,
      );
    });
  });
}
