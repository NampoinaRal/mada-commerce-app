import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart';

import 'auth_api.dart';

/// This device, as described to the server when signing in, so that the
/// member recognises it in the list of their sessions.
class DeviceDescription {
  /// Creates the description.
  const DeviceDescription(this.type, this.name);

  /// Kind of device.
  final DeviceType type;

  /// Name of the model, such as "Samsung SM-A515F" or "iPhone 15". May be
  /// empty.
  final String name;
}

/// Describes this device from the information of the system.
Future<DeviceDescription> describeDevice([DeviceInfoPlugin? plugin]) async {
  final info = plugin ?? DeviceInfoPlugin();
  try {
    if (Platform.isAndroid) {
      final android = await info.androidInfo;
      final manufacturer = android.manufacturer.trim();
      final model = android.model.trim();
      final name = model.toLowerCase().startsWith(manufacturer.toLowerCase())
          ? model
          : '${_capitalized(manufacturer)} $model'.trim();
      return DeviceDescription(DeviceType.android, name);
    }
    if (Platform.isIOS) {
      final ios = await info.iosInfo;
      return DeviceDescription(
        DeviceType.ios,
        ios.modelName.isNotEmpty ? ios.modelName : ios.model,
      );
    }
  } on Exception {
    // The name is only a help: the session opens without it.
  }
  return DeviceDescription(
    Platform.isAndroid
        ? DeviceType.android
        : Platform.isIOS
        ? DeviceType.ios
        : DeviceType.other,
    '',
  );
}

String _capitalized(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
