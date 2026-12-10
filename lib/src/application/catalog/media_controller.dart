import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalog/media.dart';
import '../../data/catalog/photo_picker.dart';
import 'products_controller.dart';

final mediaApiProvider = Provider<MediaApi>(
  (ref) => MediaApi(ref.watch(shopClientProvider)),
);

/// Takes or chooses photos on the device.
final photoPickerProvider = Provider<PhotoPicker>((ref) => SystemPhotoPicker());

/// The images the app has read, by ID: null for an image the shop does not
/// show, or could not give.
///
/// Images asked at the same moment, such as those of a page of products,
/// are read together in one request.
final knownMediaProvider = NotifierProvider<MediaCache, Map<int, Media?>>(
  MediaCache.new,
);

class MediaCache extends Notifier<Map<int, Media?>> {
  final _pending = <int>{};
  var _scheduled = false;

  @override
  Map<int, Media?> build() {
    // Another shop has other images.
    ref.watch(mediaApiProvider);
    _pending.clear();
    return const {};
  }

  /// Reads the image [id] soon, if it is not known yet. Can be called while
  /// building a widget.
  void request(int id) {
    if (state.containsKey(id) || !_pending.add(id) || _scheduled) {
      return;
    }
    _scheduled = true;
    // After the current frame, which may ask for other images.
    Timer.run(_flush);
  }

  Future<void> _flush() async {
    _scheduled = false;
    if (!ref.mounted || _pending.isEmpty) {
      return;
    }
    final ids = {..._pending};
    _pending.clear();
    final api = ref.read(mediaApiProvider);
    List<Media> found;
    try {
      found = await api.byIds(ids);
    } on Object {
      // Shown as missing; asked again when the shop is read again.
      found = const [];
    }
    if (!ref.mounted || ref.read(mediaApiProvider) != api) {
      return;
    }
    state = {
      ...state,
      for (final id in ids) id: null,
      for (final media in found) media.id: media,
    };
  }

  /// Sends [photo] to the shop and returns the new image.
  Future<Media> upload(PickedPhoto photo) async {
    final media = await ref
        .read(mediaApiProvider)
        .upload(photo.bytes, filename: photo.name);
    if (ref.mounted) {
      remember(media);
      ref.invalidate(mediaLibraryProvider);
    }
    return media;
  }

  /// Keeps [media], such as an image just sent.
  void remember(Media media) => state = {...state, media.id: media};

  /// Forgets the image [id], deleted from the shop.
  void forget(int id) => state = {...state}..remove(id);

  /// Reads again the images that could not be read.
  void retryMissing() =>
      state = {for (final MapEntry(:key, :value) in state.entries) key: ?value};
}

/// The images loaded so far, page after page.
class MediaLibrary {
  const MediaLibrary({
    required this.items,
    required this.total,
    required this.page,
    required this.hasMore,
    this.isLoadingMore = false,
    this.moreError,
  });

  final List<Media> items;
  final int total;
  final int page;
  final bool hasMore;
  final bool isLoadingMore;

  /// Why the next page could not be loaded.
  final Object? moreError;

  MediaLibrary copyWith({
    List<Media>? items,
    int? total,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
    Object? Function()? moreError,
  }) => MediaLibrary(
    items: items ?? this.items,
    total: total ?? this.total,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    moreError: moreError == null ? this.moreError : moreError(),
  );
}

/// The images of the shop that MadaCommerce shows, the most recent first.
final mediaLibraryProvider =
    AsyncNotifierProvider.autoDispose<MediaLibraryController, MediaLibrary>(
      MediaLibraryController.new,
    );

class MediaLibraryController extends AsyncNotifier<MediaLibrary> {
  static const _perPage = 30;

  @override
  Future<MediaLibrary> build() async {
    final page = await ref.watch(mediaApiProvider).list(perPage: _perPage);
    _remember(page.items);
    return MediaLibrary(
      items: page.items,
      total: page.total,
      page: 1,
      hasMore: page.hasNextPage,
    );
  }

  void _remember(List<Media> items) {
    final cache = ref.read(knownMediaProvider.notifier);
    for (final media in items) {
      cache.remember(media);
    }
  }

  /// Loads the next page, once at a time.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        !current.hasMore ||
        current.isLoadingMore ||
        state.isLoading) {
      return;
    }
    state = AsyncData(
      current.copyWith(isLoadingMore: true, moreError: () => null),
    );
    try {
      final page = await ref
          .read(mediaApiProvider)
          .list(page: current.page + 1, perPage: _perPage);
      if (!ref.mounted) {
        return;
      }
      _remember(page.items);
      // An image sent meanwhile moves the others to the next page.
      final known = {for (final media in current.items) media.id};
      state = AsyncData(
        current.copyWith(
          items: [
            ...current.items,
            ...page.items.where((media) => !known.contains(media.id)),
          ],
          total: page.total,
          page: current.page + 1,
          hasMore: page.hasNextPage,
          isLoadingMore: false,
        ),
      );
    } on Object catch (error) {
      if (ref.mounted) {
        state = AsyncData(
          current.copyWith(isLoadingMore: false, moreError: () => error),
        );
      }
    }
  }

  /// Deletes the image [id]. The shop refuses while it is used anywhere on
  /// the site.
  Future<void> delete(int id) async {
    await ref.read(mediaApiProvider).delete(id);
    ref.read(knownMediaProvider.notifier).forget(id);
    final current = state.value;
    if (ref.mounted && current != null) {
      state = AsyncData(
        current.copyWith(
          items: [
            for (final media in current.items)
              if (media.id != id) media,
          ],
          total: current.total - 1,
        ),
      );
    }
  }

  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
  }
}
