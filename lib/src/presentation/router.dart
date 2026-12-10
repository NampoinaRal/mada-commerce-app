import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/auth/auth_controller.dart';
import '../application/auth/auth_state.dart';
import 'auth/sign_in_screen.dart';
import 'catalog/attributes_screen.dart';
import 'catalog/categories_screen.dart';
import 'catalog/product_form_screen.dart';
import 'catalog/product_list_screen.dart';
import 'catalog/variations_screen.dart';
import 'home/home_screen.dart';
import 'media/media_library_screen.dart';
import 'routes.dart';
import 'sessions/sessions_screen.dart';
import 'shop/members_screen.dart';
import 'shop/settings_screen.dart';
import 'start_screen.dart';

/// Screen a member in [state] may see, when they are on [location].
///
/// Returns null to stay on [location].
String? redirectFor(AsyncValue<AuthState> state, String location) {
  final auth = state.value;
  if (auth == null || state.isLoading || auth is ShopUnreachable) {
    return location == Routes.start ? null : Routes.start;
  }
  if (auth is SignedOut) {
    return location == Routes.signIn ? null : Routes.signIn;
  }
  // Signed in.
  return location == Routes.start || location == Routes.signIn
      ? Routes.home
      : null;
}

/// Navigation of the app, which follows the signed-in state: the sign-in form
/// for a visitor, the screens of the shop for a member.
final routerProvider = Provider<GoRouter>((ref) {
  final auth = ValueNotifier(ref.read(authControllerProvider));
  ref.listen(authControllerProvider, (_, next) => auth.value = next);
  ref.onDispose(auth.dispose);

  final router = GoRouter(
    initialLocation: Routes.start,
    refreshListenable: auth,
    redirect: (context, state) =>
        redirectFor(auth.value, state.matchedLocation),
    routes: [
      GoRoute(
        path: Routes.start,
        builder: (context, state) => const StartScreen(),
      ),
      GoRoute(
        path: Routes.signIn,
        builder: (context, state) => const SignInScreen(),
      ),
      GoRoute(
        path: Routes.home,
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: Routes.sessions,
        builder: (context, state) => const SessionsScreen(),
      ),
      GoRoute(
        path: Routes.products,
        builder: (context, state) => const ProductListScreen(),
        routes: [
          GoRoute(
            path: 'new',
            builder: (context, state) => const ProductFormScreen(),
          ),
          GoRoute(
            path: ':id',
            redirect: (context, state) =>
                _productId(state) == null ? Routes.products : null,
            builder: (context, state) =>
                ProductFormScreen(id: _productId(state)),
            routes: [
              GoRoute(
                path: 'variations',
                builder: (context, state) =>
                    VariationsScreen(productId: _productId(state)!),
                routes: [
                  GoRoute(
                    path: 'new',
                    builder: (context, state) =>
                        VariationFormScreen(productId: _productId(state)!),
                  ),
                  GoRoute(
                    path: ':variationId',
                    redirect: (context, state) =>
                        _idOf(state, 'variationId') == null
                        ? Routes.variations(_productId(state)!)
                        : null,
                    builder: (context, state) => VariationFormScreen(
                      productId: _productId(state)!,
                      id: _idOf(state, 'variationId'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: Routes.categories,
        builder: (context, state) => const CategoriesScreen(),
        routes: [
          GoRoute(
            path: 'new',
            builder: (context, state) => const CategoryFormScreen(),
          ),
          GoRoute(
            path: ':id',
            redirect: (context, state) =>
                _idOf(state, 'id') == null ? Routes.categories : null,
            builder: (context, state) =>
                CategoryFormScreen(id: _idOf(state, 'id')),
          ),
        ],
      ),
      GoRoute(
        path: Routes.attributes,
        builder: (context, state) => const AttributesScreen(),
        routes: [
          GoRoute(
            path: ':id',
            redirect: (context, state) =>
                _idOf(state, 'id') == null ? Routes.attributes : null,
            builder: (context, state) =>
                AttributeScreen(id: _idOf(state, 'id')!),
          ),
        ],
      ),
      GoRoute(
        path: Routes.images,
        builder: (context, state) => const MediaLibraryScreen(),
      ),
      GoRoute(
        path: Routes.settings,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: Routes.members,
        builder: (context, state) => const MembersScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

int? _productId(GoRouterState state) => _idOf(state, 'id');

int? _idOf(GoRouterState state, String parameter) =>
    int.tryParse(state.pathParameters[parameter] ?? '');
