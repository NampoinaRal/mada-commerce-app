import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/data/api/site_address.dart';

Matcher refused(SiteAddressProblem problem) => throwsA(
  isA<SiteAddressException>().having((e) => e.problem, 'problem', problem),
);

void main() {
  group('parseSiteAddress', () {
    test('adds HTTPS and keeps the site only', () {
      expect(parseSiteAddress('  Tsena.mg  '), Uri.parse('https://tsena.mg'));
      expect(
        parseSiteAddress('https://www.tsena.mg/shop/?page=2#top'),
        Uri.parse('https://www.tsena.mg/shop'),
      );
      expect(
        parseSiteAddress('https://tsena.mg:8443/'),
        Uri.parse('https://tsena.mg:8443'),
      );
    });

    test('refuses empty and invalid addresses', () {
      expect(() => parseSiteAddress('   '), refused(SiteAddressProblem.empty));
      for (final input in [
        'tsena',
        'not an address',
        'ftp://tsena.mg',
        'https://user:secret@tsena.mg',
        'https://-tsena.mg',
      ]) {
        expect(
          () => parseSiteAddress(input),
          refused(SiteAddressProblem.invalid),
          reason: input,
        );
      }
    });

    test('refuses HTTP: tokens never travel in clear', () {
      expect(
        () => parseSiteAddress('http://tsena.mg'),
        refused(SiteAddressProblem.insecure),
      );
      expect(
        () => parseSiteAddress('http://tsena.mg', allowDevelopmentHosts: true),
        refused(SiteAddressProblem.insecure),
      );
      expect(
        () => parseSiteAddress('http://localhost:8888'),
        refused(SiteAddressProblem.insecure),
      );
    });

    test('accepts HTTP for a development computer in debug builds', () {
      expect(
        parseSiteAddress('http://10.0.2.2:8888/', allowDevelopmentHosts: true),
        Uri.parse('http://10.0.2.2:8888'),
      );
      expect(
        parseSiteAddress('http://localhost:8888', allowDevelopmentHosts: true),
        Uri.parse('http://localhost:8888'),
      );
    });
  });
}
