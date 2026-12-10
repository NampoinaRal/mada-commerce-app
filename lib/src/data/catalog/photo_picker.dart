import 'package:image_picker/image_picker.dart';

/// Where a new photo comes from.
enum PhotoSource {
  /// Taken now with the camera.
  camera,

  /// Chosen among the photos of the phone.
  gallery,
}

/// A photo chosen on the device, ready to send.
class PickedPhoto {
  const PickedPhoto({required this.bytes, required this.name});

  final List<int> bytes;

  /// Name of the file, with its extension.
  final String name;
}

/// Takes or chooses a photo on the device.
abstract interface class PhotoPicker {
  /// The photo taken or chosen, or null when the member gave up.
  Future<PickedPhoto?> pick(PhotoSource source);
}

/// [PhotoPicker] of the system: the camera app and the photo picker.
///
/// Photos are made at most [maxSide] pixels wide and high, as JPEG of
/// quality [quality]: large enough for a product page, and quick to send
/// over a mobile connection.
class SystemPhotoPicker implements PhotoPicker {
  SystemPhotoPicker({
    ImagePicker? picker,
    this.maxSide = 2048,
    this.quality = 85,
  }) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;
  final double maxSide;
  final int quality;

  @override
  Future<PickedPhoto?> pick(PhotoSource source) async {
    final file = await _picker.pickImage(
      source: switch (source) {
        PhotoSource.camera => ImageSource.camera,
        PhotoSource.gallery => ImageSource.gallery,
      },
      maxWidth: maxSide,
      maxHeight: maxSide,
      imageQuality: quality,
      // The place and date of the photo are not needed, and asking for them
      // would need the permission to read all photos on iOS.
      requestFullMetadata: false,
    );
    if (file == null) {
      return null;
    }
    return PickedPhoto(bytes: await file.readAsBytes(), name: file.name);
  }
}
