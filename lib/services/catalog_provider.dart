/// An optional source of verified music entities. Playback remains keyed by
/// [videoId]; catalog IDs are never inferred from a video's title or channel.
abstract interface class CatalogProvider {
  Future<CatalogTrack?> trackForVideo(String videoId);
  Future<CatalogArtist?> artist(String canonicalId);
  Future<CatalogAlbum?> album(String canonicalId);
  Future<List<CatalogAlbum>> discography(String artistId);
}

class CatalogTrack {
  const CatalogTrack({
    required this.canonicalId,
    required this.title,
    required this.artistIds,
    required this.albumIds,
  });
  final String canonicalId;
  final String title;
  final List<String> artistIds;
  final List<String> albumIds;
}

class CatalogArtist {
  const CatalogArtist({
    required this.canonicalId,
    required this.name,
    this.artworkUrl,
  });
  final String canonicalId;
  final String name;
  final String? artworkUrl;
}

class CatalogAlbum {
  const CatalogAlbum({
    required this.canonicalId,
    required this.title,
    required this.artistIds,
    required this.trackIds,
    this.artworkUrl,
  });
  final String canonicalId;
  final String title;
  final List<String> artistIds;
  final List<String> trackIds;
  final String? artworkUrl;
}
