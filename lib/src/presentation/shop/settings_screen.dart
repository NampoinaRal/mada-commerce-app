import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/shop/shop_controllers.dart';
import '../../data/api/api_client.dart';
import '../../data/api/api_exception.dart';
import '../../data/shop/settings.dart';
import '../dialogs.dart';

/// The settings of the shop: its name and the channels buyers send their
/// cart on.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return switch (ref.watch(settingsResourceProvider)) {
      AsyncValue(:final value?, isLoading: false) => _SettingsForm(
        key: ValueKey(value.etag),
        resource: value,
      ),
      AsyncError(:final error) => Scaffold(
        appBar: AppBar(title: Text(l10n.settingsTitle)),
        body: FailureView(
          error: error,
          onRetry: () => ref.invalidate(settingsResourceProvider),
        ),
      ),
      _ => Scaffold(
        appBar: AppBar(title: Text(l10n.settingsTitle)),
        body: const Center(child: CircularProgressIndicator()),
      ),
    };
  }
}

class _SettingsForm extends ConsumerStatefulWidget {
  const _SettingsForm({super.key, required this.resource});

  final ApiResource<ShopSettings> resource;

  @override
  ConsumerState<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends ConsumerState<_SettingsForm> {
  final _form = GlobalKey<FormState>();
  late ShopSettings _saved = widget.resource.data;
  late String _etag = widget.resource.etag!;
  late final _name = TextEditingController(text: _saved.shopName);
  late final _phone = TextEditingController(text: _saved.whatsappPhone);
  late final _url = TextEditingController(text: _saved.messengerUrl);
  late bool _whatsapp = _saved.whatsappEnabled;
  late bool _messenger = _saved.messengerEnabled;
  Map<String, List<String>> _errors = const {};
  bool _busy = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    for (final field in [_name, _phone, _url]) {
      field.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _url.dispose();
    super.dispose();
  }

  ShopSettings get _current => ShopSettings(
    shopName: _name.text,
    whatsappEnabled: _whatsapp,
    whatsappPhone: _phone.text,
    messengerEnabled: _messenger,
    messengerUrl: _url.text,
  );

  bool get _isDirty => _current.changesFrom(_saved).isNotEmpty;

  String? _error(String key) => _errors[key]?.join('\n');

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    final changes = _current.changesFrom(_saved);
    final l10n = AppLocalizations.of(context);
    if (changes.isEmpty) {
      showMessage(context, l10n.settingsSaved);
      return;
    }
    setState(() {
      _busy = true;
      _errors = const {};
    });
    try {
      final saved = await ref
          .read(settingsApiProvider)
          .update(etag: _etag, changes: changes);
      if (!mounted) {
        return;
      }
      // The shop keeps the contacts in its own form: show them so.
      setState(() {
        _busy = false;
        _saved = saved.data;
        _etag = saved.etag ?? _etag;
        _name.text = saved.data.shopName;
        _phone.text = saved.data.whatsappPhone;
        _url.text = saved.data.messengerUrl;
      });
      showMessage(context, l10n.settingsSaved);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      if (error.isConflict) {
        if (await confirmReload(context)) {
          ref.invalidate(settingsResourceProvider);
        }
      } else if (error.fieldErrors.isNotEmpty) {
        setState(() => _errors = error.fieldErrors);
      } else {
        showMessage(context, failureMessage(l10n, error));
      }
    }
  }

  Future<void> _leave() async {
    final l10n = AppLocalizations.of(context);
    if (await confirm(
          context,
          title: l10n.productDiscardTitle,
          body: l10n.settingsDiscardBody,
          action: l10n.productDiscard,
        ) &&
        mounted) {
      setState(() => _leaving = true);
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    String? contactRequired(bool enabled, String? value) =>
        enabled && (value ?? '').trim().isEmpty
        ? l10n.settingsContactRequired
        : null;

    return PopScope(
      canPop: _leaving || !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _leave();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.settingsTitle)),
        bottomNavigationBar: SaveBar(
          label: l10n.save,
          onPressed: _busy ? null : _save,
        ),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 16),
            children: [
              if (_busy) const LinearProgressIndicator(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextFormField(
                  controller: _name,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: l10n.settingsShopName,
                    errorText: _error('shop_name'),
                  ),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? l10n.settingsShopNameRequired
                      : null,
                ),
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.settingsContactTitle,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(l10n.settingsContactHint),
                    if (_error('contact_channels') case final error?)
                      Text(
                        error,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    if (!_whatsapp && !_messenger) ...[
                      const SizedBox(height: 8),
                      Text(
                        l10n.settingsNoChannel,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                  ],
                ),
              ),
              SwitchListTile(
                title: Text(l10n.settingsWhatsapp),
                subtitle: _error('contact_channels.whatsapp.enabled') == null
                    ? null
                    : Text(_error('contact_channels.whatsapp.enabled')!),
                value: _whatsapp,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _whatsapp = value),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextFormField(
                  controller: _phone,
                  enabled: !_busy,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: l10n.settingsWhatsappPhone,
                    helperText: l10n.settingsWhatsappPhoneHint,
                    helperMaxLines: 2,
                    errorText: _error('contact_channels.whatsapp.phone'),
                    errorMaxLines: 3,
                  ),
                  validator: (value) => contactRequired(_whatsapp, value),
                ),
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                title: Text(l10n.settingsMessenger),
                subtitle: _error('contact_channels.messenger.enabled') == null
                    ? null
                    : Text(_error('contact_channels.messenger.enabled')!),
                value: _messenger,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _messenger = value),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextFormField(
                  controller: _url,
                  enabled: !_busy,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: l10n.settingsMessengerUrl,
                    helperText: l10n.settingsMessengerUrlHint,
                    helperMaxLines: 2,
                    errorText: _error('contact_channels.messenger.url'),
                    errorMaxLines: 3,
                  ),
                  validator: (value) => contactRequired(_messenger, value),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
