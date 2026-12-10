import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/application/auth/auth_controller.dart';
import 'package:madacommerce/src/application/auth/auth_state.dart';
import 'package:madacommerce/src/application/auth/sessions_controller.dart';
import 'package:madacommerce/src/application/providers.dart';
import 'package:madacommerce/src/data/api/api_discovery.dart';
import 'package:madacommerce/src/data/api/api_exception.dart';
import 'package:madacommerce/src/data/api/site_address.dart';
import 'package:madacommerce/src/data/auth/auth_api.dart';
import 'package:madacommerce/src/data/auth/device.dart';
import 'package:madacommerce/src/data/auth/member.dart';

import '../support/fake_shop.dart';

void main() {
  late FakeShop shop;
  late MemoryCredentialStore store;

  ProviderContainer container() {
    final container = ProviderContainer(
      overrides: [
        httpClientProvider.overrideWithValue(shop.client),
        credentialStoreProvider.overrideWithValue(store),
        deviceProvider.overrideWith(
          (ref) async => const DeviceDescription(DeviceType.android, 'Pixel 7'),
        ),
        allowDevelopmentHostsProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<AuthState> start(ProviderContainer c) =>
      c.read(authControllerProvider.future);

  setUp(() {
    shop = FakeShop();
    store = MemoryCredentialStore();
  });

  group('at launch', () {
    test('asks to sign in, with the last shop', () async {
      store.site = Uri.parse('https://tsena.mg');

      final state = await start(container());

      expect(state, isA<SignedOut>());
      expect((state as SignedOut).lastSite, Uri.parse('https://tsena.mg'));
      expect(state.endedBy, isNull);
    });

    test('opens the stored session with the current role', () async {
      final session = shop.openSession();
      store.credentials = shop.credentialsOf(session, role: 'collaborator');

      final state = await start(container());

      expect(state, isA<SignedIn>());
      expect((state as SignedIn).member.role, MemberRole.owner);
      expect(store.credentials!.refreshToken, session.refresh);
      expect(store.credentials!.member.role, MemberRole.owner);
    });

    test('tells when the shop cannot be reached, then tries again', () async {
      store.credentials = shop.credentialsOf(shop.openSession());
      shop.offline = true;
      final c = container();

      final state = await start(c);
      expect(state, isA<ShopUnreachable>());
      expect((state as ShopUnreachable).error.code, ApiException.networkError);
      expect(state.member.name, 'Hery');
      expect(store.credentials, isNotNull);

      shop.offline = false;
      await c.read(authControllerProvider.notifier).retry();
      expect(c.read(authControllerProvider).value, isA<SignedIn>());
    });

    test('tells why a session closed elsewhere ended', () async {
      final session = shop.openSession();
      store.credentials = shop.credentialsOf(session);
      session.revoked = 'account_disabled';

      final state = await start(container());

      expect(state, isA<SignedOut>());
      expect((state as SignedOut).endedBy?.code, 'account_disabled');
      expect(state.lastSite, Uri.parse('https://tsena.mg'));
      expect(store.credentials, isNull);
    });
  });

  group('signing in', () {
    test('opens a session named after the device', () async {
      final c = container();
      await start(c);

      await c
          .read(authControllerProvider.notifier)
          .signIn(
            address: 'Tsena.mg',
            email: ' hery@tsena.mg ',
            password: 'Secret 123',
          );

      final state = c.read(authControllerProvider).value;
      expect(state, isA<SignedIn>());
      expect(
        (state as SignedIn).connection.site,
        Uri.parse('https://tsena.mg'),
      );
      expect(shop.sessions.values.single.deviceName, 'Pixel 7');
      expect(
        store.credentials!.refreshToken,
        shop.sessions.values.single.refresh,
      );
      // The access token from signing in is used at once: no renewal.
      expect(await state.connection.tokens.accessToken(), isNotNull);
      expect(shop.sessions.values.single.refreshes, 0);
    });

    test('throws the reason of a refusal, and stays signed out', () async {
      final c = container();
      await start(c);
      final controller = c.read(authControllerProvider.notifier);

      await expectLater(
        controller.signIn(
          address: 'http://tsena.mg',
          email: 'hery@tsena.mg',
          password: 'Secret 123',
        ),
        throwsA(isA<SiteAddressException>()),
      );
      await expectLater(
        controller.signIn(
          address: 'tsena.mg',
          email: 'hery@tsena.mg',
          password: 'wrong',
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'authentication_failed',
          ),
        ),
      );

      shop.roles['hery@tsena.mg'] = null;
      await expectLater(
        controller.signIn(
          address: 'tsena.mg',
          email: 'hery@tsena.mg',
          password: 'Secret 123',
        ),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'forbidden')),
      );

      expect(c.read(authControllerProvider).value, isA<SignedOut>());
      expect(store.credentials, isNull);
    });

    test('tells a site without MadaCommerce', () async {
      final c = container();
      await start(c);
      shop.failWith = 404;

      await expectLater(
        c
            .read(authControllerProvider.notifier)
            .signIn(address: 'tsena.mg', email: 'a', password: 'b'),
        throwsA(isA<ApiDiscoveryException>()),
      );
    });
  });

  group('while signed in', () {
    Future<(ProviderContainer, FakeSession)> signedIn() async {
      final session = shop.openSession();
      store.credentials = shop.credentialsOf(session);
      final c = container();
      await start(c);
      return (c, session);
    }

    test('renews an expired access token for the requests', () async {
      final (c, session) = await signedIn();
      session.accessExpired = true;

      final me = await c
          .read(apiClientProvider)
          .get('/users/me', parse: (json) => json);

      expect(me.data['name'], 'Hery');
      expect(session.refreshes, 2);
    });

    test('signs out when the session is closed from another device', () async {
      final (c, session) = await signedIn();
      session
        ..revoked = 'session_expired'
        ..accessExpired = true;

      await expectLater(
        c.read(apiClientProvider).get('/users/me', parse: (json) => json),
        throwsA(isA<ApiException>()),
      );

      final state = c.read(authControllerProvider).value;
      expect(state, isA<SignedOut>());
      expect((state as SignedOut).endedBy?.code, 'session_expired');
      expect(store.credentials, isNull);
    });

    test('signs out: the session is closed on the shop', () async {
      final (c, session) = await signedIn();

      await c.read(authControllerProvider.notifier).signOut();

      expect(session.revoked, isNotNull);
      expect(store.credentials, isNull);
      final state = c.read(authControllerProvider).value;
      expect(state, isA<SignedOut>());
      expect((state as SignedOut).endedBy, isNull);
      expect(state.lastSite, Uri.parse('https://tsena.mg'));
    });

    test('signs out offline only when asked', () async {
      final (c, session) = await signedIn();
      final controller = c.read(authControllerProvider.notifier);
      shop.offline = true;

      await expectLater(controller.signOut(), throwsA(isA<ApiException>()));
      expect(c.read(authControllerProvider).value, isA<SignedIn>());
      expect(store.credentials, isNotNull);

      await controller.signOut(evenOffline: true);
      expect(c.read(authControllerProvider).value, isA<SignedOut>());
      expect(store.credentials, isNull);
      expect(session.revoked, isNull);
    });

    test('lists and closes the sessions of other devices', () async {
      final (c, current) = await signedIn();
      final tablet = shop.openSession(deviceName: 'Galaxy Tab');
      final old = shop.openSession(deviceName: 'Old phone');
      final sessions = c.read(sessionsProvider.notifier);

      final listed = await c.read(sessionsProvider.future);
      expect(listed.map((s) => s.deviceName), [
        'Pixel 7',
        'Galaxy Tab',
        'Old phone',
      ]);
      expect(listed.first.isCurrent, isTrue);

      await sessions.revoke(old.id);
      expect(old.revoked, isNotNull);
      expect(c.read(sessionsProvider).value, hasLength(2));

      await sessions.revokeOthers();
      expect(tablet.revoked, isNotNull);
      expect(current.revoked, isNull);
      expect(c.read(sessionsProvider).value!.single.isCurrent, isTrue);
    });
  });
}
