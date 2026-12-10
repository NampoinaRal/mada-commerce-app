import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/data/auth/credential_store.dart';

import '../../support/fake_shop.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('keeps the credentials, and the shop after signing out', () async {
    final shop = FakeShop();
    final credentials = shop.credentialsOf(shop.openSession());
    final store = SecureCredentialStore();

    expect(await store.read(), isNull);
    await store.save(credentials);

    final read = (await store.read())!;
    expect(read.refreshToken, credentials.refreshToken);
    expect(read.apiRoot, Uri.parse('https://tsena.mg/wp-json/'));
    expect(read.member.name, 'Hery');

    await store.clear();
    expect(await store.read(), isNull);
    expect(await store.lastSite(), Uri.parse('https://tsena.mg'));
  });

  test('ignores credentials it cannot read', () async {
    FlutterSecureStorage.setMockInitialValues({
      'madacommerce.credentials': '{"site": 3',
    });

    expect(await SecureCredentialStore().read(), isNull);
  });
}
