import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:madacommerce/src/data/api/api_discovery.dart';
import 'package:madacommerce/src/data/api/api_exception.dart';
import 'package:madacommerce/src/data/api/api_root.dart';

final site = Uri.parse('https://tsena.mg');

http.Response index() => http.Response(
  jsonEncode({'namespace': 'madacommerce/v1', 'routes': {}}),
  200,
  headers: {'content-type': 'application/json'},
);

void main() {
  group('discoverApiRoot', () {
    test('follows the root WordPress announces', () async {
      final requests = <String>[];
      final root = await discoverApiRoot(
        MockClient((request) async {
          requests.add('${request.method} ${request.url}');
          if (request.url.path == '/') {
            return http.Response(
              '',
              200,
              headers: {
                'link':
                    '<https://tsena.mg/wp-json/>; rel="https://api.w.org/", '
                    '<https://tsena.mg/?p=2>; rel=shortlink',
              },
            );
          }
          return index();
        }),
        site,
      );

      expect(root, ApiRoot(Uri.parse('https://tsena.mg/wp-json/')));
      expect(requests, [
        'HEAD https://tsena.mg/',
        'GET https://tsena.mg/wp-json/madacommerce/v1',
      ]);
    });

    test('supports a site without pretty permalinks', () async {
      final root = await discoverApiRoot(
        MockClient((request) async {
          if (request.url.queryParameters['rest_route'] == '/madacommerce/v1') {
            return index();
          }
          return http.Response(
            '',
            200,
            headers: {
              'link':
                  '<https://tsena.mg/?rest_route=/>; rel="https://api.w.org/"',
            },
          );
        }),
        site,
      );

      expect(root.usesQueryRoute, isTrue);
    });

    test('keeps HTTPS when the site announces HTTP behind a proxy', () async {
      final root = await discoverApiRoot(
        MockClient((request) async {
          if (request.url.path == '/') {
            return http.Response(
              '',
              200,
              headers: {
                'link': '<http://tsena.mg/wp-json/>; rel="https://api.w.org/"',
              },
            );
          }
          expect(request.url.scheme, 'https');
          return index();
        }),
        site,
      );

      expect(root.root.scheme, 'https');
    });

    test(
      'reads the page when HEAD gives no link, then tries /wp-json/',
      () async {
        final methods = <String>[];
        final root = await discoverApiRoot(
          MockClient((request) async {
            methods.add(request.method);
            return request.url.path == '/'
                ? http.Response('<html></html>', 200)
                : index();
          }),
          site,
        );

        expect(methods, ['HEAD', 'GET', 'GET']);
        expect(root, ApiRoot.conventional(site));
      },
    );

    test('tells a WordPress site without MadaCommerce', () async {
      await expectLater(
        discoverApiRoot(
          MockClient(
            (request) async => request.url.path == '/'
                ? http.Response('', 200)
                : http.Response(
                    jsonEncode({
                      'code': 'rest_no_route',
                      'message': 'No route was found.',
                      'data': {'status': 404},
                    }),
                    404,
                  ),
          ),
          site,
        ),
        throwsA(
          isA<ApiDiscoveryException>().having(
            (e) => e.problem,
            'problem',
            ApiDiscoveryProblem.pluginMissing,
          ),
        ),
      );
    });

    test('tells a site that is not WordPress', () async {
      await expectLater(
        discoverApiRoot(
          MockClient((request) async => http.Response('<html></html>', 404)),
          site,
        ),
        throwsA(
          isA<ApiDiscoveryException>().having(
            (e) => e.problem,
            'problem',
            ApiDiscoveryProblem.notWordPress,
          ),
        ),
      );
    });

    test('tells when the site cannot be reached', () async {
      await expectLater(
        discoverApiRoot(
          MockClient((request) async => throw http.ClientException('Failed')),
          site,
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiException.networkError,
          ),
        ),
      );
    });
  });

  test('apiRootFromLink ignores other links', () {
    expect(apiRootFromLink(null), isNull);
    expect(apiRootFromLink('<https://tsena.mg/?p=2>; rel=shortlink'), isNull);
    expect(
      apiRootFromLink('<https://tsena.mg/wp-json/>; rel=https://api.w.org/'),
      Uri.parse('https://tsena.mg/wp-json/'),
    );
  });
}
