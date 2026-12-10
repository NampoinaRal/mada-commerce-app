import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/application/auth/auth_controller.dart';
import 'package:madacommerce/src/application/providers.dart';
import 'package:madacommerce/src/data/auth/auth_api.dart';
import 'package:madacommerce/src/data/auth/device.dart';
import 'package:madacommerce/src/presentation/app.dart';
import 'package:madacommerce/src/presentation/auth/sign_in_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_shop.dart';

void main() {
  late FakeShop shop;
  late MemoryCredentialStore store;
  late List<Uri> opened;

  setUp(() {
    shop = FakeShop();
    store = MemoryCredentialStore();
    opened = [];
  });

  Future<void> launch(
    WidgetTester tester, {
    List<Locale> locales = const [Locale('en')],
  }) async {
    tester.platformDispatcher.localesTestValue = locales;
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          httpClientProvider.overrideWithValue(shop.client),
          credentialStoreProvider.overrideWithValue(store),
          deviceProvider.overrideWith(
            (ref) async =>
                const DeviceDescription(DeviceType.android, 'Pixel 7'),
          ),
          allowDevelopmentHostsProvider.overrideWithValue(false),
          urlOpenerProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return true;
          }),
        ],
        child: const MadaCommerceApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> signIn(
    WidgetTester tester, {
    String address = 'tsena.mg',
    String password = 'Secret 123',
  }) async {
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Address of the shop'),
      address,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email address'),
      'hery@tsena.mg',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      password,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
  }

  testWidgets('signs in and opens the home of the member', (tester) async {
    await launch(tester);
    expect(find.text('Sign in to your shop'), findsOneWidget);

    await signIn(tester);

    expect(find.text('Hello, Hery'), findsOneWidget);
    expect(find.text('Owner of tsena.mg'), findsOneWidget);
    expect(store.credentials, isNotNull);
  });

  testWidgets('shows the role of a Collaborator', (tester) async {
    shop.roles['hery@tsena.mg'] = 'collaborator';
    await launch(tester);

    await signIn(tester);

    expect(find.text('Collaborator of tsena.mg'), findsOneWidget);
  });

  testWidgets('asks to fill in the form', (tester) async {
    await launch(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Fill in this field.'), findsNWidgets(3));
    expect(shop.requests, isEmpty);
  });

  testWidgets(
    'tells a wrong password without telling whether the account exists',
    (tester) async {
      await launch(tester);

      await signIn(tester, password: 'wrong');

      expect(find.text('Email address or password incorrect.'), findsOneWidget);
      expect(find.text('Sign in to your shop'), findsOneWidget);
    },
  );

  testWidgets('refuses an address in clear, next to the field', (tester) async {
    await launch(tester);

    await signIn(tester, address: 'http://tsena.mg');

    expect(
      find.textContaining('The address must start with https://'),
      findsOneWidget,
    );
    expect(shop.requests, isEmpty);
  });

  testWidgets('opens the WordPress page of a forgotten password', (
    tester,
  ) async {
    await launch(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Address of the shop'),
      'tsena.mg',
    );

    await tester.tap(find.text('Forgot your password?'));
    await tester.pumpAndSettle();

    expect(opened, [
      Uri.parse('https://tsena.mg/wp-login.php?action=lostpassword'),
    ]);
  });

  testWidgets('opens the stored session at launch', (tester) async {
    store.credentials = shop.credentialsOf(shop.openSession());

    await launch(tester);

    expect(find.text('Hello, Hery'), findsOneWidget);
  });

  testWidgets('tells why the session ended, with the shop filled in', (
    tester,
  ) async {
    final session = shop.openSession();
    store.credentials = shop.credentialsOf(session);
    session.revoked = 'access_revoked';

    await launch(tester);

    expect(
      find.text('Your access to this shop was removed. Contact its Owner.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextFormField, 'tsena.mg'), findsOneWidget);
  });

  testWidgets('offers to try again when the shop cannot be reached', (
    tester,
  ) async {
    store.credentials = shop.credentialsOf(shop.openSession());
    shop.offline = true;

    await launch(tester);
    expect(find.text('Your shop cannot be reached'), findsOneWidget);

    shop.offline = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Hello, Hery'), findsOneWidget);
  });

  testWidgets('closes the session of another device', (tester) async {
    store.credentials = shop.credentialsOf(shop.openSession());
    final tablet = shop.openSession(deviceName: 'Galaxy Tab');
    await launch(tester);

    // Below the catalogue and the Owner's screens on the home.
    await tester.scrollUntilVisible(find.text('My sessions'), 200);
    await tester.tap(find.text('My sessions'));
    await tester.pumpAndSettle();
    expect(find.text('Pixel 7'), findsOneWidget);
    expect(find.textContaining('This device'), findsOneWidget);

    await tester.tap(find.byTooltip('Close the session of Galaxy Tab'));
    await tester.pumpAndSettle();
    expect(find.text('Close this session?'), findsOneWidget);
    await tester.tap(find.text('Close this session'));
    await tester.pumpAndSettle();

    expect(tablet.revoked, isNotNull);
    expect(find.text('Session closed.'), findsOneWidget);
    expect(find.text('Galaxy Tab'), findsNothing);
    expect(find.text('You are signed in on this device only.'), findsOneWidget);
  });

  testWidgets('signs out, also when the shop cannot be reached', (
    tester,
  ) async {
    store.credentials = shop.credentialsOf(shop.openSession());
    await launch(tester);
    shop.offline = true;

    // Below the catalogue and the Owner's screens on the home.
    await tester.scrollUntilVisible(find.text('Sign out'), 200);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Shop unreachable'), findsOneWidget);

    await tester.tap(find.text('Sign out on this phone'));
    await tester.pumpAndSettle();

    expect(find.text('Sign in to your shop'), findsOneWidget);
    expect(store.credentials, isNull);
  });

  testWidgets('speaks French when the device language is not translated', (
    tester,
  ) async {
    await launch(tester, locales: const [Locale('mg', 'MG')]);

    expect(find.text('Connexion à votre boutique'), findsOneWidget);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await launch(tester, locales: const [Locale('fr')]);
    expect(tester.takeException(), isNull);

    store.credentials = shop.credentialsOf(shop.openSession());
    shop.openSession(deviceName: 'Galaxy Tab');
    await launch(tester, locales: const [Locale('fr')]);
    expect(tester.takeException(), isNull);
  });
}
