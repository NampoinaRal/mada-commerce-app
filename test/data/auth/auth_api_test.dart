import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:madacommerce/src/data/api/api_client.dart';
import 'package:madacommerce/src/data/api/api_exception.dart';
import 'package:madacommerce/src/data/api/api_root.dart';
import 'package:madacommerce/src/data/auth/auth_api.dart';
import 'package:madacommerce/src/data/auth/member.dart';

final now = DateTime.utc(2026, 12, 10, 8);

AuthApi api(Future<http.Response> Function(http.Request) handler) => AuthApi(
  ApiClient(
    root: ApiRoot(Uri.parse('https://tsena.mg/wp-json/')),
    httpClient: MockClient(handler),
  ),
  clock: () => now,
);

http.Response json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

const user = {
  'id': 7,
  'name': 'Hery',
  'email': 'hery@tsena.mg',
  'role': 'collaborator',
  'locale': 'fr_FR',
  'capabilities': ['madacommerce_access', 'madacommerce_manage_catalog'],
};

void main() {
  test(
    'signs in with the device, and reads the tokens and the member',
    () async {
      late Map<String, dynamic> sent;
      final grant =
          await api((request) async {
            expect(request.url.path, '/wp-json/madacommerce/v1/auth/login');
            expect(request.headers.containsKey('Authorization'), isFalse);
            sent = jsonDecode(request.body) as Map<String, dynamic>;
            return json({
              'data': {
                'access_token': 'a1',
                'token_type': 'Bearer',
                'expires_in': 900,
                'refresh_token': 'r1',
                'refresh_expires_in': 2592000,
                'user': user,
              },
            });
          }).login(
            email: 'hery@tsena.mg',
            password: 'Secret 123',
            deviceType: DeviceType.android,
            deviceName: 'x' * 150,
          );

      expect(sent['device_type'], 'android');
      expect((sent['device_name'] as String).length, 100);
      expect(grant.accessToken, 'a1');
      expect(grant.accessExpiresAt, now.add(const Duration(minutes: 15)));
      expect(grant.refreshExpiresAt, now.add(const Duration(days: 30)));
      expect(grant.member.role, MemberRole.collaborator);
      expect(grant.member.can(Capability.manageCatalog), isTrue);
      expect(grant.member.can(Capability.manageSettings), isFalse);
    },
  );

  test('tells an answer without tokens as unexpected', () async {
    await expectLater(
      api(
        (request) async => json({
          'data': {'access_token': 'a1', 'user': user},
        }),
      ).refresh('r1'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.code,
          'code',
          ApiException.unexpectedResponse,
        ),
      ),
    );
  });

  test('refuses a member with an unknown role', () {
    expect(
      () => Member.fromJson({...user, 'role': 'administrator'}),
      throwsFormatException,
    );
  });

  test('lists the sessions', () async {
    final sessions = await api(
      (request) async => json({
        'data': [
          {
            'id': 'abc',
            'device_type': 'ios',
            'device_name': 'iPhone 15',
            'created_at': '2026-12-01T10:00:00Z',
            'last_activity_at': '2026-12-10T08:00:00Z',
            'expires_at': '2027-01-09T08:00:00Z',
            'is_current': true,
          },
          {
            'id': 'def',
            'device_type': 'windows-phone',
            'created_at': '2026-11-01T10:00:00Z',
          },
        ],
      }),
    ).sessions();

    expect(sessions.first.deviceType, DeviceType.ios);
    expect(sessions.first.isCurrent, isTrue);
    expect(sessions.first.lastActivityAt, DateTime.utc(2026, 12, 10, 8));
    expect(sessions.last.deviceType, DeviceType.other);
    expect(sessions.last.deviceName, '');
    expect(sessions.last.lastActivityAt, sessions.last.createdAt);
  });

  test('closes one session, or the others', () async {
    final sent = <String>[];
    final auth = api((request) async {
      sent.add('${request.method} ${request.url.path}');
      return http.Response('', 204);
    });

    await auth.revokeSession('abc');
    await auth.revokeOtherSessions();
    await auth.logout();

    expect(sent, [
      'DELETE /wp-json/madacommerce/v1/auth/sessions/abc',
      'POST /wp-json/madacommerce/v1/auth/sessions/revoke-others',
      'POST /wp-json/madacommerce/v1/auth/logout',
    ]);
  });
}
