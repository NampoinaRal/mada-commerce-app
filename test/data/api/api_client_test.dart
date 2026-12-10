import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:madacommerce/src/data/api/api_client.dart';
import 'package:madacommerce/src/data/api/api_exception.dart';
import 'package:madacommerce/src/data/api/api_root.dart';
import 'package:mocktail/mocktail.dart';

class MockTokens extends Mock implements AccessTokens {}

final root = ApiRoot(Uri.parse('https://tsena.mg/wp-json/'));

http.Response json(
  Object body, {
  int status = 200,
  Map<String, String> headers = const {},
}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8', ...headers},
);

Map<String, dynamic> product(Map<String, dynamic> json) => json;

void main() {
  setUpAll(() {
    registerFallbackValue(const ApiException(code: 'fallback'));
  });

  group('ApiClient', () {
    test('reads a resource with its version', () async {
      late http.Request sent;
      final client = ApiClient(
        root: root,
        httpClient: MockClient((request) async {
          sent = request;
          return json(
            {
              'data': {'id': 12, 'name': 'Lamba mena'},
            },
            headers: {'etag': '"v3"'},
          );
        }),
      );

      final resource = await client.get('/products/12', parse: product);

      expect(resource.data, {'id': 12, 'name': 'Lamba mena'});
      expect(resource.etag, '"v3"');
      expect(sent.method, 'GET');
      expect(
        sent.url,
        Uri.parse('https://tsena.mg/wp-json/madacommerce/v1/products/12'),
      );
      expect(sent.headers['Accept'], 'application/json');
      expect(sent.headers.containsKey('Authorization'), isFalse);
    });

    test('reads a page of a collection', () async {
      final client = ApiClient(
        root: root,
        httpClient: MockClient((request) async {
          expect(request.url.queryParameters, {'page': '2', 'per_page': '1'});
          return json({
            'data': [
              {'id': 13},
            ],
            'meta': {'total': 3, 'total_pages': 3, 'page': 2, 'per_page': 1},
          });
        }),
      );

      final page = await client.list(
        '/products',
        parse: (item) => item['id'] as int,
        query: {'page': '2', 'per_page': '1'},
      );

      expect(page.items, [13]);
      expect(page.total, 3);
      expect(page.hasNextPage, isTrue);
    });

    test('sends changes as JSON with the version read', () async {
      late http.Request sent;
      final client = ApiClient(
        root: root,
        httpClient: MockClient((request) async {
          sent = request;
          return json(
            {
              'data': {'id': 12, 'name': 'Lamba manga'},
            },
            headers: {'etag': '"v4"'},
          );
        }),
      );

      final changed = await client.patch(
        '/products/12',
        etag: '"v3"',
        body: {'name': 'Lamba manga'},
        parse: product,
      );

      expect(sent.method, 'PATCH');
      expect(sent.headers['If-Match'], '"v3"');
      expect(sent.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(sent.body), {'name': 'Lamba manga'});
      expect(changed.etag, '"v4"');
    });

    test('deletes without reading an empty answer', () async {
      final client = ApiClient(
        root: root,
        httpClient: MockClient((request) async {
          expect(request.method, 'DELETE');
          expect(request.headers['If-Match'], '"v4"');
          return http.Response('', 204);
        }),
      );

      await client.delete('/products/12', etag: '"v4"');
    });

    test('throws the error of the API with its code', () async {
      final client = ApiClient(
        root: root,
        httpClient: MockClient(
          (request) async => json({
            'code': 'etag_mismatch',
            'message': 'The product was changed.',
            'data': {'status': 412},
          }, status: 412),
        ),
      );

      await expectLater(
        client.patch(
          '/products/12',
          etag: '"v1"',
          body: {'name': 'x'},
          parse: product,
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'etag_mismatch')
              .having((e) => e.isConflict, 'isConflict', isTrue),
        ),
      );
    });

    test('tells an answer that is not the API', () async {
      for (final response in [
        http.Response('<html>Maintenance</html>', 200),
        http.Response('<html>Bad gateway</html>', 502),
        json({'items': []}),
      ]) {
        final client = ApiClient(
          root: root,
          httpClient: MockClient((request) async => response),
        );

        await expectLater(
          client.get('/products/12', parse: product),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              ApiException.unexpectedResponse,
            ),
          ),
        );
      }
    });

    test('tells network failures and timeouts', () async {
      final offline = ApiClient(
        root: root,
        httpClient: MockClient(
          (request) async => throw const SocketException('No route'),
        ),
      );
      await expectLater(
        offline.get('/products', parse: product),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiException.networkError,
          ),
        ),
      );

      final slow = ApiClient(
        root: root,
        timeout: const Duration(milliseconds: 10),
        httpClient: MockClient((request) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return json({'data': {}});
        }),
      );
      await expectLater(
        slow.get('/products', parse: product),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiException.timeout,
          ),
        ),
      );
    });

    group('with a signed-in member', () {
      late MockTokens tokens;

      setUp(() {
        tokens = MockTokens();
      });

      http.Response expired() => json({
        'code': 'authentication_failed',
        'message': 'Authentication failed.',
        'data': {'status': 401},
      }, status: 401);

      test('sends the access token', () async {
        when(() => tokens.accessToken()).thenAnswer((_) async => 'access-1');
        final client = ApiClient(
          root: root,
          tokens: tokens,
          httpClient: MockClient((request) async {
            expect(request.headers['Authorization'], 'Bearer access-1');
            return json({'data': {}});
          }),
        );

        await client.get('/users/me', parse: product);
      });

      test(
        'renews an expired access token once and sends the request again',
        () async {
          var current = 'access-1';
          when(() => tokens.accessToken()).thenAnswer((_) async => current);
          when(() => tokens.renew('access-1')).thenAnswer((_) async {
            current = 'access-2';
            return true;
          });
          final seen = <String?>[];
          final client = ApiClient(
            root: root,
            tokens: tokens,
            httpClient: MockClient((request) async {
              seen.add(request.headers['Authorization']);
              return request.headers['Authorization'] == 'Bearer access-2'
                  ? json({
                      'data': {'id': 1},
                    })
                  : expired();
            }),
          );

          final me = await client.post(
            '/products',
            body: {'name': 'Sobika'},
            parse: product,
          );

          expect(me.data, {'id': 1});
          expect(seen, ['Bearer access-1', 'Bearer access-2']);
          verify(() => tokens.renew('access-1')).called(1);
        },
      );

      test('sends an upload again, whole, after renewing the token', () async {
        var current = 'access-1';
        when(() => tokens.accessToken()).thenAnswer((_) async => current);
        when(() => tokens.renew('access-1')).thenAnswer((_) async {
          current = 'access-2';
          return true;
        });
        final bodies = <String>[];
        final client = ApiClient(
          root: root,
          tokens: tokens,
          httpClient: MockClient((request) async {
            bodies.add(latin1.decode(request.bodyBytes));
            return request.headers['Authorization'] == 'Bearer access-2'
                ? json({
                    'data': {'id': 7},
                  }, status: 201)
                : expired();
          }),
        );

        final created = await client.upload(
          '/media',
          file: const FileUpload(
            field: 'file',
            bytes: [0xFF, 0xD8, 0xFF, 1, 2],
            filename: 'lamba.jpg',
          ),
          fields: {'alt_text': 'Lamba mena'},
          parse: product,
        );

        expect(created.data, {'id': 7});
        expect(bodies, hasLength(2));
        for (final body in bodies) {
          expect(body, contains('name="file"; filename="lamba.jpg"'));
          expect(body, contains('name="alt_text"'));
          expect(body, contains('Lamba mena'));
          expect(body, contains(latin1.decode([0xFF, 0xD8, 0xFF, 1, 2])));
        }
      });

      test('gives up when the token cannot be renewed', () async {
        when(() => tokens.accessToken()).thenAnswer((_) async => 'access-1');
        when(() => tokens.renew(any())).thenAnswer((_) async => false);
        final client = ApiClient(
          root: root,
          tokens: tokens,
          httpClient: MockClient((request) async => expired()),
        );

        await expectLater(
          client.get('/users/me', parse: product),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'authentication_failed',
            ),
          ),
        );
      });

      test('renews only once, even when the new token is refused', () async {
        var current = 'access-1';
        when(() => tokens.accessToken()).thenAnswer((_) async => current);
        when(() => tokens.renew(any())).thenAnswer((_) async {
          current = 'access-2';
          return true;
        });
        var requests = 0;
        final client = ApiClient(
          root: root,
          tokens: tokens,
          httpClient: MockClient((request) async {
            requests++;
            return expired();
          }),
        );

        await expectLater(
          client.get('/users/me', parse: product),
          throwsA(isA<ApiException>()),
        );
        expect(requests, 2);
        verify(() => tokens.renew(any())).called(1);
      });

      test(
        'ends the session after a revoked session, without renewing',
        () async {
          when(() => tokens.accessToken()).thenAnswer((_) async => 'access-1');
          when(() => tokens.sessionEnded(any())).thenAnswer((_) async {});
          final client = ApiClient(
            root: root,
            tokens: tokens,
            httpClient: MockClient(
              (request) async => json({
                'code': 'session_expired',
                'message': 'Your session has expired.',
                'data': {'status': 401},
              }, status: 401),
            ),
          );

          await expectLater(
            client.get('/users/me', parse: product),
            throwsA(
              isA<ApiException>().having(
                (e) => e.code,
                'code',
                'session_expired',
              ),
            ),
          );
          verifyNever(() => tokens.renew(any()));
          verify(
            () => tokens.sessionEnded(
              any(
                that: isA<ApiException>().having(
                  (e) => e.code,
                  'code',
                  'session_expired',
                ),
              ),
            ),
          ).called(1);
        },
      );

      test('keeps the session when a permission is missing', () async {
        when(() => tokens.accessToken()).thenAnswer((_) async => 'access-1');
        final client = ApiClient(
          root: root,
          tokens: tokens,
          httpClient: MockClient(
            (request) async => json({
              'code': 'forbidden',
              'message': 'Sorry.',
              'data': {'status': 403},
            }, status: 403),
          ),
        );

        await expectLater(
          client.get('/settings', parse: product),
          throwsA(isA<ApiException>()),
        );
        verifyNever(() => tokens.sessionEnded(any()));
      });

      test('sends no token on requests without a member', () async {
        when(() => tokens.accessToken()).thenAnswer((_) async => 'access-1');
        final client = ApiClient(
          root: root,
          tokens: tokens,
          httpClient: MockClient((request) async {
            expect(request.headers.containsKey('Authorization'), isFalse);
            return json({'data': {}});
          }),
        );

        await client.post(
          '/auth/login',
          body: {'email': 'a@b.mg'},
          parse: product,
          authenticated: false,
        );
        verifyNever(() => tokens.accessToken());
      });
    });
  });
}
