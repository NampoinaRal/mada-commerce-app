import '../api/api_client.dart';

/// Settings of the shop: its name and the channels buyers use to send their
/// cart.
class ShopSettings {
  /// Creates the settings.
  const ShopSettings({
    required this.shopName,
    this.whatsappEnabled = false,
    this.whatsappPhone = '',
    this.messengerEnabled = false,
    this.messengerUrl = '',
  });

  /// Reads the settings of the API.
  factory ShopSettings.fromJson(Map<String, dynamic> json) {
    final channels = _map(json['contact_channels']);
    final whatsapp = _map(channels['whatsapp']);
    final messenger = _map(channels['messenger']);
    return ShopSettings(
      shopName: _string(json['shop_name']),
      whatsappEnabled: whatsapp['enabled'] == true,
      whatsappPhone: _string(whatsapp['phone']),
      messengerEnabled: messenger['enabled'] == true,
      messengerUrl: _string(messenger['url']),
    );
  }

  /// Name of the shop, shown to buyers.
  final String shopName;

  /// Whether buyers can send their cart on WhatsApp.
  final bool whatsappEnabled;

  /// WhatsApp number, in international format, digits only.
  final String whatsappPhone;

  /// Whether buyers can send their cart on Messenger.
  final bool messengerEnabled;

  /// Messenger link of the shop.
  final String messengerUrl;

  /// The fields that differ from [before], in the partial form the API
  /// takes.
  Map<String, Object?> changesFrom(ShopSettings before) {
    Map<String, Object?> channel(
      bool enabled,
      bool enabledBefore,
      String field,
      String value,
      String valueBefore,
    ) => {
      if (enabled != enabledBefore) 'enabled': enabled,
      if (value.trim() != valueBefore) field: value.trim(),
    };

    final whatsapp = channel(
      whatsappEnabled,
      before.whatsappEnabled,
      'phone',
      whatsappPhone,
      before.whatsappPhone,
    );
    final messenger = channel(
      messengerEnabled,
      before.messengerEnabled,
      'url',
      messengerUrl,
      before.messengerUrl,
    );
    return {
      if (shopName.trim() != before.shopName) 'shop_name': shopName.trim(),
      if (whatsapp.isNotEmpty || messenger.isNotEmpty)
        'contact_channels': {
          if (whatsapp.isNotEmpty) 'whatsapp': whatsapp,
          if (messenger.isNotEmpty) 'messenger': messenger,
        },
    };
  }

  static Map<String, dynamic> _map(Object? value) =>
      value is Map<String, dynamic> ? value : const {};

  static String _string(Object? value) => value is String ? value : '';
}

/// The `/settings` route, for Owners.
class SettingsApi {
  /// Creates the API.
  const SettingsApi(this._client);

  final ApiClient _client;

  /// The settings, with their ETag.
  Future<ApiResource<ShopSettings>> get() =>
      _client.get('/settings', parse: ShopSettings.fromJson);

  /// Changes the settings read with [etag]; returns them as saved, with the
  /// contacts in the form the shop keeps.
  Future<ApiResource<ShopSettings>> update({
    required String etag,
    required Map<String, Object?> changes,
  }) => _client.patch(
    '/settings',
    etag: etag,
    body: changes,
    parse: ShopSettings.fromJson,
  );
}
