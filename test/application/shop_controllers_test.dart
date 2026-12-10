import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/application/auth/auth_controller.dart';
import 'package:madacommerce/src/application/providers.dart';
import 'package:madacommerce/src/application/shop/shop_controllers.dart';
import 'package:madacommerce/src/data/api/api_exception.dart';
import 'package:madacommerce/src/data/auth/member.dart';
import 'package:madacommerce/src/data/shop/members.dart';

import '../support/fake_shop.dart';

Matcher apiError(String code) =>
    throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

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

  setUp(() => shop = FakeShop());

  test(
    'settings are changed with their ETag, as the shop keeps them',
    () async {
      final c = await signedIn();
      final read = await c.read(settingsApiProvider).get();

      final saved = await c
          .read(settingsApiProvider)
          .update(
            etag: read.etag!,
            changes: {
              'contact_channels': {
                'whatsapp': {'enabled': true, 'phone': '+261 34 00 000 00'},
              },
            },
          );
      expect(saved.data.whatsappPhone, '261340000000');
      expect(saved.data.whatsappEnabled, isTrue);

      // The ETag changed: the one read before is refused.
      await expectLater(
        c
            .read(settingsApiProvider)
            .update(etag: read.etag!, changes: {'shop_name': 'X'}),
        apiError('precondition_failed'),
      );
    },
  );

  group('members', () {
    test('change role and status with the ETag read just before', () async {
      final soa = shop.addMember('Soa');
      final c = await signedIn();
      c.listen(membersProvider, (_, _) {});
      final members = await c.read(membersProvider.future);
      expect(members.map((m) => m.name), ['Hery', 'Soa']);
      final controller = c.read(membersProvider.notifier);

      // Changed elsewhere since the list was read: the change goes on.
      soa['display_name'] = 'Soa R.';
      await controller.changeRole(members.last, MemberRole.owner);
      expect(soa['role'], 'owner');
      expect(
        (await c.read(membersProvider.future)).last.role,
        MemberRole.owner,
      );

      await controller.changeStatus(members.last, MemberStatus.inactive);
      expect(soa['status'], 'inactive');
    });

    test('a deactivated member is signed out at once', () async {
      final soa = shop.addMember('Soa');
      final tablet = shop.openSession(email: soa['email'] as String);
      final c = await signedIn();
      c.listen(membersProvider, (_, _) {});
      final member = (await c.read(membersProvider.future)).last;

      await c
          .read(membersProvider.notifier)
          .changeStatus(member, MemberStatus.inactive);
      expect(tablet.revoked, 'account_disabled');
    });

    test('revoking the access removes the member', () async {
      shop.addMember('Soa');
      final c = await signedIn();
      c.listen(membersProvider, (_, _) {});
      final member = (await c.read(membersProvider.future)).last;

      await c.read(membersProvider.notifier).revoke(member);
      expect(await c.read(membersProvider.future), hasLength(1));
    });

    test('nobody changes their own role', () async {
      final c = await signedIn();
      c.listen(membersProvider, (_, _) {});
      final me = (await c.read(membersProvider.future)).single;

      await expectLater(
        c.read(membersProvider.notifier).changeRole(me, MemberRole.owner),
        apiError('self_role_change_forbidden'),
      );
    });
  });

  group('invitations', () {
    test('are sent, sent again and cancelled', () async {
      final c = await signedIn();
      c.listen(invitationsProvider, (_, _) {});
      final controller = c.read(invitationsProvider.notifier);

      final invitation = await controller.invite(' Soa@Tsena.mg ');
      expect(invitation.email, 'soa@tsena.mg');
      expect(invitation.emailSent, isTrue);
      expect(await c.read(invitationsProvider.future), hasLength(1));

      await expectLater(
        controller.invite('soa@tsena.mg'),
        apiError('invitation_already_active'),
      );

      final resent = await controller.resend(invitation);
      expect(resent.emailSent, isTrue);
      expect(shop.invitationEmails, ['soa@tsena.mg', 'soa@tsena.mg']);

      await controller.cancel(invitation);
      expect((await c.read(invitationsProvider.future)).single.isOpen, isFalse);
      await expectLater(
        controller.cancel(invitation),
        apiError('invitation_not_pending'),
      );
    });

    test('tell when the email could not be sent', () async {
      shop.mailFails = true;
      final c = await signedIn();
      c.listen(invitationsProvider, (_, _) {});

      final invitation = await c
          .read(invitationsProvider.notifier)
          .invite('soa@tsena.mg');
      expect(invitation.emailSent, isFalse);
    });

    test('a member cannot be invited', () async {
      final c = await signedIn();
      c.listen(invitationsProvider, (_, _) {});

      await expectLater(
        c.read(invitationsProvider.notifier).invite('hery@tsena.mg'),
        apiError('already_member'),
      );
    });
  });
}
