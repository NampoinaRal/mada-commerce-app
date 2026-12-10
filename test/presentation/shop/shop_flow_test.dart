import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/application/auth/auth_controller.dart';
import 'package:madacommerce/src/application/providers.dart';
import 'package:madacommerce/src/data/auth/auth_api.dart';
import 'package:madacommerce/src/data/auth/device.dart';
import 'package:madacommerce/src/presentation/app.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_shop.dart';

void main() {
  late FakeShop shop;

  setUp(() => shop = FakeShop());

  Future<void> launch(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    String role = 'owner',
  }) async {
    shop.roles['hery@tsena.mg'] = role;
    tester.platformDispatcher.localesTestValue = [locale];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          httpClientProvider.overrideWithValue(shop.client),
          credentialStoreProvider.overrideWithValue(
            MemoryCredentialStore(
              shop.credentialsOf(shop.openSession(), role: role),
            ),
          ),
          deviceProvider.overrideWith(
            (ref) async =>
                const DeviceDescription(DeviceType.android, 'Pixel 7'),
          ),
          allowDevelopmentHostsProvider.overrideWithValue(false),
        ],
        child: const MadaCommerceApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Scrolls the screen, down then up, until [finder] is built.
  Future<Finder> reveal(WidgetTester tester, Finder finder) async {
    final screen = find
        .byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        )
        .first;
    for (final delta in [200.0, -200.0]) {
      if (finder.evaluate().isNotEmpty) {
        break;
      }
      try {
        await tester.scrollUntilVisible(
          finder,
          delta,
          scrollable: screen,
          maxScrolls: 30,
        );
      } on StateError {
        // Not in this direction.
      }
    }
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    return finder.last;
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(await reveal(tester, find.text(text)));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    final field = await reveal(tester, find.widgetWithText(TextField, label));
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
  }

  /// Opens the menu of actions [tooltip], then chooses [action].
  Future<void> choose(
    WidgetTester tester,
    String tooltip,
    String action,
  ) async {
    await tester.tap(find.byTooltip(tooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(action).last);
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> whatsapp() =>
      (shop.settings['contact_channels'] as Map)['whatsapp']
          as Map<String, dynamic>;

  testWidgets('a Collaborator does not see the Owner screens', (tester) async {
    await launch(tester, role: 'collaborator');
    expect(find.text('Products'), findsOneWidget);
    expect(find.text('Shop settings'), findsNothing);
    expect(find.text('Members'), findsNothing);
  });

  testWidgets('changes the name and the contact channels of the shop', (
    tester,
  ) async {
    await launch(tester);
    await tap(tester, 'Shop settings');
    expect(
      find.text('No channel is on: buyers cannot send their cart.'),
      findsOneWidget,
    );

    await type(tester, 'Shop name', 'Tsena Kely');
    await tap(tester, 'WhatsApp');
    await tap(tester, 'Save');
    expect(
      find.text('Fill in this contact before turning the channel on.'),
      findsOneWidget,
    );
    expect(shop.settings['shop_name'], 'Tsena');

    await type(tester, 'WhatsApp number', '+261 34 00 000 00');
    await type(tester, 'Messenger link', 'https://example.com/tsena');
    await tap(tester, 'Save');
    // The shop refuses the link and keeps the rest unchanged.
    expect(find.text('The url is not valid.'), findsOneWidget);
    expect(shop.settings['shop_name'], 'Tsena');

    await type(tester, 'Messenger link', '');
    await tap(tester, 'Save');
    expect(find.text('Settings saved.'), findsOneWidget);
    expect(shop.settings['shop_name'], 'Tsena Kely');
    expect(whatsapp(), {'enabled': true, 'phone': '261340000000'});
    // Shown as the shop keeps it.
    expect(find.text('261340000000'), findsOneWidget);
    expect(
      find.text('No channel is on: buyers cannot send their cart.'),
      findsNothing,
    );

    // Saved: leaving does not ask.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Shop settings'), findsOneWidget);
  });

  testWidgets('asks before leaving unsaved settings, and reloads them when '
      'they changed elsewhere', (tester) async {
    await launch(tester);
    await tap(tester, 'Shop settings');
    await type(tester, 'Shop name', 'Tsena Kely');

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tap(tester, 'Cancel');

    // Another device saves first.
    shop.settings
      ..['shop_name'] = 'Tsena Be'
      ..['_version'] = 2;
    await tap(tester, 'Save');
    expect(find.text('Changed on another device'), findsOneWidget);
    await tap(tester, 'Reload');
    expect(find.text('Tsena Be'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Products'), findsOneWidget);
  });

  testWidgets('changes the role, the status and the access of members', (
    tester,
  ) async {
    final soa = shop.addMember('Soa');
    final tahina = shop.addMember('Tahina', role: 'owner');
    await launch(tester);
    await tap(tester, 'Members');

    // Their own role, status and access are not offered.
    expect(find.text('Hery (you)'), findsOneWidget);
    expect(find.byTooltip('Actions for Hery'), findsNothing);
    expect(find.text('soa@tsena.mg\nCollaborator'), findsOneWidget);

    await choose(tester, 'Actions for Soa', 'Make Owner');
    expect(find.text('Make Soa an Owner?'), findsOneWidget);
    await tap(tester, 'Make Owner');
    expect(find.text('Soa is now an Owner.'), findsOneWidget);
    expect(soa['role'], 'owner');
    expect(find.text('soa@tsena.mg\nOwner'), findsOneWidget);

    await choose(tester, 'Actions for Tahina', 'Deactivate');
    await tap(tester, 'Deactivate');
    expect(find.text('Tahina is deactivated.'), findsOneWidget);
    expect(find.text('tahina@tsena.mg\nOwner · deactivated'), findsOneWidget);
    await choose(tester, 'Actions for Tahina', 'Reactivate');
    await tap(tester, 'Reactivate');
    expect(tahina['status'], 'active');

    // Cancelling a confirmation changes nothing.
    await choose(tester, 'Actions for Soa', 'Remove the access');
    await tap(tester, 'Cancel');
    expect(shop.members, hasLength(3));
    await choose(tester, 'Actions for Soa', 'Remove the access');
    await tap(tester, 'Remove the access');
    expect(find.text('Soa no longer has access to the shop.'), findsOneWidget);
    expect(find.text('Soa'), findsNothing);

    await tester.enterText(find.byType(TextField), 'tah');
    await tester.pumpAndSettle();
    expect(find.text('Tahina'), findsOneWidget);
    expect(find.text('Hery (you)'), findsNothing);
    await tester.enterText(find.byType(TextField), 'nobody');
    await tester.pumpAndSettle();
    expect(find.text('No member matches.'), findsOneWidget);
  });

  testWidgets('invites, sends again and cancels', (tester) async {
    shop.addInvitation('old@tsena.mg', status: 'accepted');
    await launch(tester);
    await tap(tester, 'Members');

    await tap(tester, 'Invite');
    await tester.enterText(find.byType(TextField).last, 'soa@tsena');
    await tap(tester, 'Send');
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Soa@Tsena.mg');
    await tap(tester, 'Send');
    expect(find.text('Invitation sent to soa@tsena.mg.'), findsOneWidget);
    // The invitations show, the newest first.
    expect(find.textContaining('Waiting for an answer'), findsOneWidget);
    expect(find.textContaining('Accepted'), findsOneWidget);
    expect(find.byTooltip('Actions for old@tsena.mg'), findsNothing);

    await tap(tester, 'Invite');
    await tester.enterText(find.byType(TextField).last, 'hery@tsena.mg');
    await tap(tester, 'Send');
    expect(
      find.text(
        'The account with this address is already a member of the shop.',
      ),
      findsOneWidget,
    );

    shop.mailFails = true;
    await choose(tester, 'Actions for soa@tsena.mg', 'Send again');
    expect(
      find.text(
        'The invitation to soa@tsena.mg is saved, but the email could not be '
        'sent. Check that the site can send emails, then send it again.',
      ),
      findsOneWidget,
    );
    shop.mailFails = false;
    await choose(tester, 'Actions for soa@tsena.mg', 'Send again');
    expect(
      find.text(
        'Invitation sent again to soa@tsena.mg. The previous link no longer '
        'works.',
      ),
      findsOneWidget,
    );

    await choose(tester, 'Actions for soa@tsena.mg', 'Cancel the invitation');
    expect(find.text('Cancel the invitation to soa@tsena.mg?'), findsOneWidget);
    await tester.tap(find.text('Cancel the invitation').last);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Invitation to soa@tsena.mg cancelled. Its link no longer works.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Cancelled'), findsOneWidget);
    expect(find.byTooltip('Actions for soa@tsena.mg'), findsNothing);
  });

  testWidgets('fits a small phone with large text, in French', (tester) async {
    tester.view
      ..physicalSize = const Size(640, 1136)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    shop
      ..addMember('Soa Rakotomalala')
      ..addInvitation('tahina.randrianarisoa@tsena.mg');
    await launch(tester, locale: const Locale('fr'));

    await tap(tester, 'Paramètres de la boutique');
    await reveal(tester, find.text('Lien Messenger'));
    expect(tester.takeException(), isNull);
    // pageBack() knows the English tooltip only.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tap(tester, 'Membres');
    expect(find.text('Soa Rakotomalala'), findsOneWidget);
    await tester.tap(find.text('Invitations'));
    await tester.pumpAndSettle();
    expect(find.text('tahina.randrianarisoa@tsena.mg'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tap(tester, 'Inviter');
    expect(find.text('Inviter un collaborateur'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
