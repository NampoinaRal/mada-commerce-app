import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';

/// First screen of the app, until a member signs in.
class WelcomeScreen extends StatelessWidget {
  /// Creates the screen.
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.appTitle, style: text.labelLarge),
                  const SizedBox(height: 8),
                  Text(
                    l10n.welcomeTitle,
                    style: text.headlineMedium,
                    semanticsLabel: l10n.welcomeTitle,
                  ),
                  const SizedBox(height: 16),
                  Text(l10n.welcomeBody, style: text.bodyLarge),
                  const SizedBox(height: 24),
                  Text(l10n.welcomeComingSoon, style: text.bodyMedium),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
