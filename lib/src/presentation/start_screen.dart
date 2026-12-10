import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../application/auth/auth_controller.dart';
import '../application/auth/auth_state.dart';
import 'error_messages.dart';

/// Shown while the session of this device opens, and when the shop cannot be
/// reached to open it.
class StartScreen extends ConsumerWidget {
  /// Creates the screen.
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(authControllerProvider);
    final unreachable = state.value is ShopUnreachable && !state.isLoading
        ? state.value! as ShopUnreachable
        : null;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: unreachable == null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 16),
                        Text(l10n.startOpening),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          l10n.startUnreachableTitle,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 8),
                        Text(unreachable.site.host),
                        const SizedBox(height: 16),
                        Text(apiErrorMessage(l10n, unreachable.error)),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: () =>
                              ref.read(authControllerProvider.notifier).retry(),
                          child: Text(l10n.retry),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => ref
                              .read(authControllerProvider.notifier)
                              .signOut(evenOffline: true),
                          child: Text(l10n.startUnreachableSignOut),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
