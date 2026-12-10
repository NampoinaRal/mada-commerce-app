import 'package:flutter/services.dart' show TextInput;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/auth/auth_controller.dart';
import '../../application/auth/auth_state.dart';
import '../../data/api/site_address.dart';
import 'auth_messages.dart';

/// Opens an address in the browser of the device.
typedef UrlOpener = Future<bool> Function(Uri uri);

/// How the sign-in screen opens the page of a forgotten password.
final urlOpenerProvider = Provider<UrlOpener>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// Sign-in form: address of the shop, email address and password.
class SignInScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _address = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidePassword = true;
  bool _busy = false;
  String? _error;
  String? _addressError;

  @override
  void initState() {
    super.initState();
    final state = ref.read(authControllerProvider).value;
    if (state is SignedOut && state.lastSite != null) {
      final site = state.lastSite!;
      _address.text = site.scheme == 'https'
          ? '${site.host}${site.hasPort ? ':${site.port}' : ''}${site.path}'
          : site.toString();
    }
  }

  @override
  void dispose() {
    _address.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _addressError = null;
    });
    if (!_form.currentState!.validate()) {
      return;
    }

    setState(() => _busy = true);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .signIn(
            address: _address.text,
            email: _email.text,
            password: _password.text,
          );
      TextInput.finishAutofillContext();
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      final message = signInErrorMessage(AppLocalizations.of(context), error);
      setState(() {
        if (error is SiteAddressException) {
          _addressError = message;
        } else {
          _error = message;
        }
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _forgotPassword() async {
    final l10n = AppLocalizations.of(context);
    final Uri site;
    try {
      site = parseSiteAddress(
        _address.text,
        allowDevelopmentHosts: ref.read(allowDevelopmentHostsProvider),
      );
    } on SiteAddressException catch (error) {
      setState(() => _addressError = signInErrorMessage(l10n, error));
      return;
    }

    final page = site.replace(
      path: '${site.path}/wp-login.php',
      queryParameters: {'action': 'lostpassword'},
    );
    final opened = await ref.read(urlOpenerProvider)(page);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.signInBrowserFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(authControllerProvider).value;
    final ended = state is SignedOut ? state.endedBy : null;
    String? required(String? value) =>
        value == null || value.trim().isEmpty ? l10n.signInRequired : null;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.signInTitle,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(l10n.signInIntro),
                      if (ended != null) ...[
                        const SizedBox(height: 16),
                        _Notice(sessionEndedMessage(l10n, ended)),
                      ],
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _address,
                        decoration: InputDecoration(
                          labelText: l10n.signInAddress,
                          hintText: l10n.signInAddressHint,
                          errorText: _addressError,
                          errorMaxLines: 3,
                        ),
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.url],
                        validator: required,
                        enabled: !_busy,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _email,
                        decoration: InputDecoration(
                          labelText: l10n.signInEmail,
                        ),
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [
                          AutofillHints.email,
                          AutofillHints.username,
                        ],
                        validator: required,
                        enabled: !_busy,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _password,
                        decoration: InputDecoration(
                          labelText: l10n.signInPassword,
                          suffixIcon: IconButton(
                            tooltip: _hidePassword
                                ? l10n.signInShowPassword
                                : l10n.signInHidePassword,
                            icon: Icon(
                              _hidePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () =>
                                setState(() => _hidePassword = !_hidePassword),
                          ),
                        ),
                        obscureText: _hidePassword,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        // Spaces may belong to a password.
                        validator: (value) => value == null || value.isEmpty
                            ? l10n.signInRequired
                            : null,
                        onFieldSubmitted: (_) => _busy ? null : _submit(),
                        enabled: !_busy,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        _Notice(_error!, error: true),
                      ],
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  semanticsLabel: l10n.signInSubmit,
                                ),
                              )
                            : Text(l10n.signInSubmit),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _busy ? null : _forgotPassword,
                        child: Text(l10n.signInForgotPassword),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A message above the form, announced by screen readers.
class _Notice extends StatelessWidget {
  const _Notice(this.message, {this.error = false});

  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: error ? colors.errorContainer : colors.secondaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          message,
          style: TextStyle(
            color: error
                ? colors.onErrorContainer
                : colors.onSecondaryContainer,
          ),
        ),
      ),
    );
  }
}
