import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/catalog/media_controller.dart';
import '../../data/api/api_exception.dart';
import '../../data/catalog/media.dart';
import '../../data/catalog/photo_picker.dart';
import '../dialogs.dart';
import '../error_messages.dart';
import 'choose_image.dart';
import 'media_image.dart';

/// The images of the shop that MadaCommerce shows: those sent from the app
/// and those the catalogue uses.
///
/// With [picking], a tap chooses an image and closes the screen with it;
/// otherwise it opens the image, which can be deleted there.
class MediaLibraryScreen extends ConsumerWidget {
  const MediaLibraryScreen({super.key, this.picking = false});

  final bool picking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final library = ref.watch(mediaLibraryProvider);

    Future<void> add() async {
      final source = await showModalBottomSheet<PhotoSource>(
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
                onTap: () => Navigator.pop(context, PhotoSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(l10n.imageFromPhone),
                onTap: () => Navigator.pop(context, PhotoSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (source == null || !context.mounted) {
        return;
      }
      final media = await sendPhoto(context, ref, source);
      if (media != null && picking && context.mounted) {
        Navigator.pop(context, media);
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(picking ? l10n.imagesPickTitle : l10n.imagesTitle),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: add,
        icon: const Icon(Icons.add_photo_alternate_outlined),
        label: Text(l10n.imagesAdd),
      ),
      body: switch (library) {
        AsyncValue(value: final MediaLibrary images) => RefreshIndicator(
          onRefresh: () => ref.read(mediaLibraryProvider.notifier).reload(),
          child: _Grid(
            library: images,
            onTap: (media) {
              if (picking) {
                Navigator.pop(context, media);
              } else {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (context) => _MediaScreen(media: media),
                  ),
                );
              }
            },
          ),
        ),
        AsyncValue(:final Object error) => FailureView(
          error: error,
          onRetry: () => ref.invalidate(mediaLibraryProvider),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Grid extends ConsumerWidget {
  const _Grid({required this.library, required this.onTap});

  final MediaLibrary library;
  final ValueChanged<Media> onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final items = library.items;
    final moreError = library.moreError;

    return CustomScrollView(
      // Pulling down reloads even a short list.
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          sliver: SliverToBoxAdapter(
            child: Text(items.isEmpty ? l10n.imagesEmpty : l10n.imagesIntro),
          ),
        ),
        SliverPadding(
          // Room for the button over the last row.
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 128,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: items.length + (library.hasMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index >= items.length) {
                if (moreError != null) {
                  return IconButton(
                    tooltip: l10n.retry,
                    icon: const Icon(Icons.refresh),
                    onPressed: () =>
                        ref.read(mediaLibraryProvider.notifier).loadMore(),
                  );
                }
                // The end of the list is in sight: the next page comes.
                Future.microtask(
                  () => ref.read(mediaLibraryProvider.notifier).loadMore(),
                );
                return const Center(child: CircularProgressIndicator());
              }
              final media = items[index];
              return Semantics(
                button: true,
                label: media.altText.isEmpty
                    ? l10n.imagesItem(index + 1)
                    : media.altText,
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => onTap(media),
                  child: LayoutBuilder(
                    builder: (context, constraints) => MediaThumbnail(
                      id: media.id,
                      size: constraints.maxWidth,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// One image at full size, with its deletion.
class _MediaScreen extends ConsumerStatefulWidget {
  const _MediaScreen({required this.media});

  final Media media;

  @override
  ConsumerState<_MediaScreen> createState() => _MediaScreenState();
}

class _MediaScreenState extends ConsumerState<_MediaScreen> {
  bool _busy = false;

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final confirmed = await confirm(
      context,
      title: l10n.imageDeleteTitle,
      body: l10n.imageDeleteBody,
      action: l10n.delete,
    );
    if (!confirmed || !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(mediaLibraryProvider.notifier).delete(widget.media.id);
      showMessageWith(messenger, l10n.imageDeleted);
      navigator.pop();
    } on ApiException catch (error) {
      showMessageWith(messenger, apiErrorMessage(l10n, error));
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final media = widget.media;
    final details = [
      if (media.width != null && media.height != null)
        l10n.imageSize(media.width!, media.height!),
      if (media.altText.isNotEmpty) media.altText,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.imageTitle),
        actions: [
          IconButton(
            tooltip: l10n.imageDelete,
            icon: const Icon(Icons.delete_outline),
            onPressed: _busy ? null : _delete,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_busy) const LinearProgressIndicator(),
          Expanded(child: MediaPicture(media: media)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in details) Text(line),
                const SizedBox(height: 8),
                Text(
                  l10n.imageDeleteHint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
