import '../api/api_client.dart';

/// An image of the shop that MadaCommerce can show and use: uploaded through
/// MadaCommerce, or already used by the catalogue.
class Media {
  const Media({
    required this.id,
    this.url,
    this.thumbnailUrl,
    this.width,
    this.height,
    this.altText = '',
    this.mimeType = '',
  });

  /// Reads a media of the API.
  ///
  /// Throws a [TypeError] or a [FormatException] for another value.
  factory Media.fromJson(Object? json) {
    final map = json as Map<String, dynamic>;
    Uri? link(Object? value) =>
        value is String && value.isNotEmpty ? Uri.parse(value) : null;
    return Media(
      id: map['id'] as int,
      url: link(map['url']),
      thumbnailUrl: link(map['thumbnail_url']),
      width: map['width'] as int?,
      height: map['height'] as int?,
      altText: map['alt_text'] as String? ?? '',
      mimeType: map['mime_type'] as String? ?? '',
    );
  }

  final int id;

  /// The image at full size.
  final Uri? url;

  /// A small copy of the image, or the image itself when it has none.
  final Uri? thumbnailUrl;
  final int? width;
  final int? height;

  /// Text describing the image to those who cannot see it.
  final String altText;
  final String mimeType;

  /// The address to show it small: the thumbnail, the image otherwise.
  Uri? get preview => thumbnailUrl ?? url;
}

/// Images of the shop (`/media`).
class MediaApi {
  const MediaApi(this._client);

  final ApiClient _client;

  /// Most media the API gives in a page, or asked by their IDs at once.
  static const pageSize = 100;

  /// A page of the images, the most recent first.
  Future<ApiPage<Media>> list({int page = 1, int perPage = 30}) => _client.list(
    '/media',
    query: {'page': '$page', 'per_page': '$perPage'},
    parse: Media.fromJson,
  );

  /// The images [ids], as far as the shop shows them: in as few requests as
  /// possible, such as one for a page of products.
  Future<List<Media>> byIds(Iterable<int> ids) async {
    final unique = ids.toSet().toList();
    final found = <Media>[];
    for (var start = 0; start < unique.length; start += pageSize) {
      final chunk = unique.skip(start).take(pageSize);
      final result = await _client.list(
        '/media',
        query: {'include': chunk.join(','), 'per_page': '$pageSize'},
        parse: Media.fromJson,
      );
      found.addAll(result.items);
    }
    return found;
  }

  /// Sends an image of [bytes], named [filename], described by [altText].
  Future<Media> upload(
    List<int> bytes, {
    required String filename,
    String altText = '',
  }) async => (await _client.upload(
    '/media',
    file: FileUpload(field: 'file', bytes: bytes, filename: filename),
    fields: {if (altText.trim().isNotEmpty) 'alt_text': altText.trim()},
    parse: Media.fromJson,
  )).data;

  /// Deletes the image and its files. The shop refuses while it is used
  /// anywhere on the site (`409 media_in_use`).
  Future<void> delete(int id) => _client.delete('/media/$id');
}
