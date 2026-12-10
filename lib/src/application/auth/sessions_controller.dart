import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/auth/auth_api.dart';
import 'auth_controller.dart';
import 'auth_state.dart';

/// The open sessions of the signed-in member, one per device.
final sessionsProvider =
    AsyncNotifierProvider.autoDispose<SessionsController, List<MobileSession>>(
      SessionsController.new,
    );

/// Lists the sessions of the member and closes those of other devices.
class SessionsController extends AsyncNotifier<List<MobileSession>> {
  AuthApi get _auth {
    final state = ref.read(authControllerProvider).value;
    if (state is! SignedIn) {
      throw StateError('No member is signed in.');
    }
    return state.connection.auth;
  }

  @override
  Future<List<MobileSession>> build() {
    // Follows the member: another session after signing in again.
    ref.watch(
      authControllerProvider.select((state) => state.value is SignedIn),
    );
    return _auth.sessions();
  }

  /// Reads the sessions again.
  Future<void> reload() async {
    final auth = _auth;
    final sessions = await AsyncValue.guard(auth.sessions);
    if (ref.mounted) {
      state = sessions;
    }
  }

  /// Closes the session of another device, then reads the sessions again.
  Future<void> revoke(String id) async {
    await _auth.revokeSession(id);
    if (ref.mounted) {
      await reload();
    }
  }

  /// Closes the sessions of every other device, then reads them again.
  Future<void> revokeOthers() async {
    await _auth.revokeOtherSessions();
    if (ref.mounted) {
      await reload();
    }
  }
}
