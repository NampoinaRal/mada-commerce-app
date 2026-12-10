import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madacommerce/src/application/auth/auth_state.dart';
import 'package:madacommerce/src/data/api/api_exception.dart';
import 'package:madacommerce/src/data/auth/member.dart';
import 'package:madacommerce/src/presentation/router.dart';
import 'package:madacommerce/src/presentation/routes.dart';
import 'package:mocktail/mocktail.dart';

class _Connection extends Mock implements ShopConnection {}

void main() {
  const member = Member(
    id: 7,
    name: 'Hery',
    email: 'hery@tsena.mg',
    role: MemberRole.collaborator,
    locale: 'fr_FR',
    capabilities: {Capability.manageCatalog},
  );

  test('waits on the start screen while the session opens', () {
    const loading = AsyncLoading<AuthState>();
    final unreachable = AsyncData<AuthState>(
      ShopUnreachable(
        member,
        Uri.parse('https://tsena.mg'),
        const ApiException(code: ApiException.networkError),
      ),
    );

    expect(redirectFor(loading, Routes.home), Routes.start);
    expect(redirectFor(loading, Routes.start), isNull);
    expect(redirectFor(unreachable, Routes.sessions), Routes.start);
  });

  test('sends a visitor to the sign-in form', () {
    const out = AsyncData<AuthState>(SignedOut());

    expect(redirectFor(out, Routes.home), Routes.signIn);
    expect(redirectFor(out, Routes.sessions), Routes.signIn);
    expect(redirectFor(out, Routes.signIn), isNull);
  });

  test('sends a member to the screens of the shop', () {
    final signedIn = AsyncData<AuthState>(SignedIn(member, _Connection()));

    expect(redirectFor(signedIn, Routes.start), Routes.home);
    expect(redirectFor(signedIn, Routes.signIn), Routes.home);
    expect(redirectFor(signedIn, Routes.sessions), isNull);
  });
}
