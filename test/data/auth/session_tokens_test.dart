import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/data/api/api_client.dart';
import 'package:madacommerce/src/data/api/api_exception.dart';
import 'package:madacommerce/src/data/api/api_root.dart';
import 'package:madacommerce/src/data/auth/auth_api.dart';
import 'package:madacommerce/src/data/auth/session_tokens.dart';

import '../../support/fake_shop.dart';

void main() {
  late FakeShop shop;
  late FakeSession session;
  late MemoryCredentialStore store;
  late DateTime now;
  ApiException? ended;

  SessionTokens tokens() {
    final credentials = shop.credentialsOf(session);
    store = MemoryCredentialStore(credentials);
    return SessionTokens(
      credentials: credentials,
      api: AuthApi(
        ApiClient(root: ApiRoot(credentials.apiRoot), httpClient: shop.client),
        clock: () => now,
      ),
      store: store,
      clock: () => now,
      onEnded: (reason) => ended = reason,
    );
  }

  setUp(() {
    shop = FakeShop();
    session = shop.openSession();
    now = DateTime.utc(2026, 12, 10, 8);
    ended = null;
  });

  test(
    'renews to get a first access token, and stores the new refresh token',
    () async {
      final first = session.refresh;
      final manager = tokens();

      expect(await manager.accessToken(), session.access);
      expect(store.credentials!.refreshToken, session.refresh);
      expect(session.refresh, isNot(first));

      // Still valid: no new renewal.
      now = now.add(const Duration(minutes: 13));
      await manager.accessToken();
      expect(session.refreshes, 1);
    },
  );

  test('renews shortly before the access token expires', () async {
    final manager = tokens();
    await manager.accessToken();

    now = now.add(const Duration(minutes: 14, seconds: 1));
    await manager.accessToken();

    expect(session.refreshes, 2);
  });

  test('renews once for requests refused at the same time', () async {
    final manager = tokens();
    final rejected = (await manager.accessToken())!;

    final results = await Future.wait([
      manager.renew(rejected),
      manager.renew(rejected),
      manager.renew(rejected),
    ]);

    expect(results, [true, true, true]);
    expect(session.refreshes, 2);
    // A request refused with the old token after the renewal: nothing to do.
    expect(await manager.renew(rejected), isTrue);
    expect(session.refreshes, 2);
  });

  test('ends the session when the shop closed it', () async {
    final manager = tokens();
    session.revoked = 'access_revoked';

    expect(await manager.accessToken(), isNull);

    expect(ended?.code, 'access_revoked');
    expect(manager.ended, isTrue);
    expect(store.credentials, isNull);
    // The shop is no longer asked.
    final asked = shop.requests.length;
    expect(await manager.renew('anything'), isFalse);
    expect(shop.requests.length, asked);
  });

  test('keeps the session when the shop cannot be reached', () async {
    final manager = tokens();
    shop.offline = true;

    await expectLater(
      manager.accessToken(),
      throwsA(
        isA<ApiException>().having(
          (e) => e.code,
          'code',
          ApiException.networkError,
        ),
      ),
    );
    expect(ended, isNull);
    expect(store.credentials, isNotNull);

    shop.offline = false;
    expect(await manager.accessToken(), session.access);
  });

  test('keeps the session when the renewal must wait', () async {
    final manager = tokens();
    shop.failWith = 502;

    await expectLater(manager.accessToken(), throwsA(isA<ApiException>()));
    expect(ended, isNull);
    expect(manager.ended, isFalse);
  });

  test('a signed-out session gives no token', () async {
    final manager = tokens();
    await manager.accessToken();

    manager.end();

    expect(await manager.accessToken(), isNull);
  });
}
