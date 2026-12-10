import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/data/auth/member.dart';
import 'package:madacommerce/src/data/shop/invitations.dart';
import 'package:madacommerce/src/data/shop/members.dart';
import 'package:madacommerce/src/data/shop/settings.dart';

void main() {
  group('ShopSettings', () {
    final settings = ShopSettings.fromJson({
      'shop_name': 'Tsena',
      'contact_channels': {
        'whatsapp': {'enabled': true, 'phone': '261340000000'},
        'messenger': {'enabled': false, 'url': ''},
      },
    });

    test('reads the settings of the API', () {
      expect(settings.shopName, 'Tsena');
      expect(settings.whatsappEnabled, isTrue);
      expect(settings.whatsappPhone, '261340000000');
      expect(settings.messengerEnabled, isFalse);
    });

    test('sends only what changed, channel by channel', () {
      const unchanged = ShopSettings(
        shopName: ' Tsena ',
        whatsappEnabled: true,
        whatsappPhone: '261340000000',
      );
      expect(unchanged.changesFrom(settings), isEmpty);

      const changed = ShopSettings(
        shopName: 'Tsena Kely',
        whatsappEnabled: true,
        whatsappPhone: '261340000000',
        messengerEnabled: true,
        messengerUrl: ' https://m.me/tsena ',
      );
      expect(changed.changesFrom(settings), {
        'shop_name': 'Tsena Kely',
        'contact_channels': {
          'messenger': {'enabled': true, 'url': 'https://m.me/tsena'},
        },
      });
    });

    test('reads missing channels as turned off', () {
      final empty = ShopSettings.fromJson({'shop_name': 'Tsena'});
      expect(empty.whatsappEnabled, isFalse);
      expect(empty.messengerUrl, '');
    });
  });

  test('a member without a public name is shown by their email', () {
    final member = ShopMember.fromJson({
      'id': 21,
      'email': 'soa@tsena.mg',
      'display_name': '',
      'role': 'owner',
      'status': 'inactive',
    });
    expect(member.name, 'soa@tsena.mg');
    expect(member.role, MemberRole.owner);
    expect(member.status, MemberStatus.inactive);
  });

  test('an invitation tells whether it can still be sent or cancelled', () {
    Invitation invitation(String status) => Invitation.fromJson({
      'id': 301,
      'email': 'soa@tsena.mg',
      'status': status,
      'date_created': '2026-12-08T09:00:00Z',
      'date_expires': '2026-12-15T09:00:00Z',
    });

    expect(invitation('pending').isOpen, isTrue);
    expect(invitation('expired').isOpen, isTrue);
    expect(invitation('accepted').isOpen, isFalse);
    expect(invitation('cancelled').isOpen, isFalse);
    expect(invitation('pending').emailSent, isNull);
    expect(
      invitation('pending').expires,
      DateTime.utc(2026, 12, 15, 9).toLocal(),
    );
    expect(
      Invitation.fromJson({
        'id': 301,
        'email': 'soa@tsena.mg',
        'status': 'pending',
        'email_sent': false,
      }).emailSent,
      isFalse,
    );
  });
}
