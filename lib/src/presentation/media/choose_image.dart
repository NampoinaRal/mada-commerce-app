import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/catalog/media_controller.dart';
import '../../data/api/api_exception.dart';
import '../../data/catalog/media.dart';
import '../../data/catalog/photo_picker.dart';
import '../dialogs.dart';
import '../error_messages.dart';
import 'media_image.dart';
import 'media_library_screen.dart';

/// Asks where the image comes from, then takes or chooses it, sending a new
/// photo to the shop. Returns the image, or null when the member gave up.
///
/// [fromShop] offers the images already on the shop.
Future<Media?> chooseImage(
  BuildContext context,
  WidgetRef ref, {
  bool fromShop = true,
}) async {
  final l10n = AppLocalizations.of(context);
  final source = await showModalBottomSheet<_Source>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      // Scrolls when large text makes the choices taller than the sheet.
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(l10n.imageTakePhoto),
            onTap: () => Navigator.pop(context, _Source.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(l10n.imageFromPhone),
            onTap: () => Navigator.pop(context, _Source.gallery),
          ),
          if (fromShop)
            ListTile(
              leading: const Icon(Icons.collections_outlined),
              title: Text(l10n.imageFromShop),
              onTap: () => Navigator.pop(context, _Source.shop),
            ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) {
    return null;
  }

  return switch (source) {
    _Source.shop => Navigator.of(context).push<Media>(
      MaterialPageRoute(
        builder: (context) => const MediaLibraryScreen(picking: true),
      ),
    ),
    _Source.camera => sendPhoto(context, ref, PhotoSource.camera),
    _Source.gallery => sendPhoto(context, ref, PhotoSource.gallery),
  };
}

enum _Source { camera, gallery, shop }

/// Takes or chooses a photo on the device and sends it to the shop, with a
/// message while it goes. Returns the new image, or null.
Future<Media?> sendPhoto(
  BuildContext context,
  WidgetRef ref,
  PhotoSource source,
) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final PickedPhoto? photo;
  try {
    photo = await ref.read(photoPickerProvider).pick(source);
  } on PlatformException {
    showMessageWith(
      messenger,
      source == PhotoSource.camera
          ? l10n.imageCameraFailed
          : l10n.imagePhotosFailed,
    );
    return null;
  }
  if (photo == null || !context.mounted) {
    return null;
  }

  final navigator = Navigator.of(context);
  // Waits for the shop; the member cannot leave meanwhile.
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 24),
            Expanded(child: Text(l10n.imageSending)),
          ],
        ),
      ),
    ),
  );
  try {
    final media = await ref.read(knownMediaProvider.notifier).upload(photo);
    showMessageWith(messenger, l10n.imageSent);
    return media;
  } on ApiException catch (error) {
    showMessageWith(messenger, apiErrorMessage(l10n, error));
    return null;
  } finally {
    navigator.pop();
  }
}

/// One image of a form, such as the main image of a product: shown small,
/// changed by a tap, removed by its button.
class ImageField extends ConsumerWidget {
  const ImageField({
    super.key,
    required this.label,
    required this.imageId,
    required this.onChanged,
    this.error,
  });

  final String label;
  final int? imageId;

  /// Null while the form cannot be changed.
  final ValueChanged<int?>? onChanged;
  final String? error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final onChanged = this.onChanged;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: MediaThumbnail(id: imageId),
      title: Text(label),
      subtitle: Text(
        error ?? (imageId == null ? l10n.imageNone : l10n.imageChange),
        style: error == null
            ? null
            : TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      trailing: imageId == null
          ? const Icon(Icons.add_photo_alternate_outlined)
          : IconButton(
              tooltip: l10n.imageRemove,
              icon: const Icon(Icons.close),
              onPressed: onChanged == null ? null : () => onChanged(null),
            ),
      enabled: onChanged != null,
      onTap: () async {
        final media = await chooseImage(context, ref);
        if (media != null) {
          onChanged?.call(media.id);
        }
      },
    );
  }
}

/// The gallery of a product: its other images, in their order on the
/// product page. A long press on an image moves it.
class GalleryField extends ConsumerWidget {
  const GalleryField({
    super.key,
    required this.ids,
    required this.onChanged,
    this.error,
  });

  final List<int> ids;

  /// Null while the form cannot be changed.
  final ValueChanged<List<int>>? onChanged;
  final String? error;

  static const _size = 88.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final onChanged = this.onChanged;
    final colors = Theme.of(context).colorScheme;

    Future<void> add() async {
      final media = await chooseImage(context, ref);
      if (media != null && !ids.contains(media.id)) {
        onChanged?.call([...ids, media.id]);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.imageGallery),
        Text(
          error ?? l10n.imageGalleryHint,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: error == null ? null : colors.error),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: _size,
          child: ReorderableListView.builder(
            scrollDirection: Axis.horizontal,
            buildDefaultDragHandles: onChanged != null,
            itemCount: ids.length,
            onReorderItem: (from, to) {
              final moved = [...ids];
              moved.insert(to, moved.removeAt(from));
              onChanged?.call(moved);
            },
            footer: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: SizedBox.square(
                dimension: _size,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: onChanged == null ? null : add,
                  child: Tooltip(
                    message: l10n.imageGalleryAdd,
                    child: const Icon(Icons.add_photo_alternate_outlined),
                  ),
                ),
              ),
            ),
            itemBuilder: (context, index) {
              final id = ids[index];
              return Padding(
                key: ValueKey(id),
                padding: EdgeInsets.only(left: index == 0 ? 0 : 8),
                child: Stack(
                  children: [
                    MediaThumbnail(id: id, size: _size),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: IconButton.filledTonal(
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        tooltip: l10n.imageGalleryRemove(index + 1),
                        icon: const Icon(Icons.close),
                        onPressed: onChanged == null
                            ? null
                            : () => onChanged([
                                for (final other in ids)
                                  if (other != id) other,
                              ]),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
