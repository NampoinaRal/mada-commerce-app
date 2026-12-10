import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'welcome/welcome_screen.dart';

/// Paths of the screens.
abstract final class Routes {
  /// First screen, until a member signs in.
  static const welcome = '/';
}

/// Navigation of the app.
///
/// The screens a member may open will depend on their role: Owners and
/// Collaborators manage the catalogue, and only Owners the shop settings and
/// the members.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: Routes.welcome,
    routes: [
      GoRoute(
        path: Routes.welcome,
        builder: (context, state) => const WelcomeScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
