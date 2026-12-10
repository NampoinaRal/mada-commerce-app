import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/catalog/media_controller.dart';
import '../../data/catalog/media.dart';

/// Makes the picture of an image address: from the network in the app,
/// replaced in the tests.
final imageLoaderProvider = Provider<ImageProvider Function(Uri url)>(
  (ref) =>
      (url) => NetworkImage(url.toString()),
);

/// The image [id] of the shop, small, filling a square of [size]: a frame
/// when there is no image, or while it loads.
class MediaThumbnail extends ConsumerWidget {
  const MediaThumbnail({super.key, required this.id, this.size = 56});

  /// The image, or null for none.
  final int? id;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = this.id;
    final colors = Theme.of(context).colorScheme;

    Widget frame(IconData icon) => ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(icon, size: size * 0.45, color: colors.onSurfaceVariant),
      ),
    );

    Widget content;
    if (id == null) {
      content = frame(Icons.image_outlined);
    } else {
      final known = ref.watch(
        knownMediaProvider.select(
          (images) => (images.containsKey(id), images[id]),
        ),
      );
      if (!known.$1) {
        ref.read(knownMediaProvider.notifier).request(id);
        content = frame(Icons.image_outlined);
      } else {
        content = switch (known.$2) {
          Media(preview: final Uri url, :final altText) => Image(
            image: ref.watch(imageLoaderProvider)(url),
            fit: BoxFit.cover,
            semanticLabel: altText.isEmpty ? null : altText,
            errorBuilder: (_, _, _) => frame(Icons.broken_image_outlined),
            frameBuilder: (_, child, frame, loaded) =>
                loaded || frame != null ? child : const SizedBox.expand(),
          ),
          _ => frame(Icons.broken_image_outlined),
        };
      }
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox.square(dimension: size, child: content),
    );
  }
}

/// [media] at full size, fitting the space given.
class MediaPicture extends ConsumerWidget {
  const MediaPicture({super.key, required this.media});

  final Media media;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = media.url ?? media.thumbnailUrl;
    if (url == null) {
      return const Center(child: Icon(Icons.broken_image_outlined, size: 64));
    }
    return Image(
      image: ref.watch(imageLoaderProvider)(url),
      fit: BoxFit.contain,
      semanticLabel: media.altText.isEmpty ? null : media.altText,
      loadingBuilder: (_, child, progress) => progress == null
          ? child
          : const Center(child: CircularProgressIndicator()),
      errorBuilder: (_, _, _) =>
          const Center(child: Icon(Icons.broken_image_outlined, size: 64)),
    );
  }
}
