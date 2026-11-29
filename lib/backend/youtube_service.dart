import 'dart:convert';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import 'scrapingant_client.dart';
import 'audio_client.dart';

/// A wrapper around youtube_explode_dart that provides **automatic retry
/// with transparent fallback** across multiple connection strategies,
/// plus **pagination** via `loadMore()`.
class YouTubeService {
  /// Connection strategies, ordered by preference.
  /// `null` means "direct" (no proxy).
  static const _proxyKey = String.fromEnvironment('SCRAPINGANT_API_KEY');
  final List<String?> _strategies = [
    null,
    if (_proxyKey.isNotEmpty) 'scrapingant',
  ];

  /// Index of the strategy that succeeded last time (sticky preference).
  // Sharing this hint is safe; clients and pagination remain session-owned.
  static int _preferredStrategy = 0;

  /// The currently active explode instance.
  YoutubeExplode? _yt;

  /// Last search result list — needed for pagination.
  VideoSearchList? _lastSearchList;
  bool _disposed = false;

  YouTubeService();

  /* ------------------------------------------------------------------ */
  /*  public API                                                        */
  /* ------------------------------------------------------------------ */

  /// Search YouTube and return raw JSON.
  /// Automatically retries across all strategies before throwing.
  Future<String> searchVideos(String query) async {
    _lastSearchList = null; // reset pagination on new search
    Object? lastError;
    final preferredStrategy = _preferredStrategy % _strategies.length;

    for (var attempt = 0; attempt < _strategies.length; attempt++) {
      if (_disposed) throw StateError('Search session closed');
      final idx = (preferredStrategy + attempt) % _strategies.length;
      try {
        final yt = _getClient(idx);
        final results = await yt.search
            .search(query)
            .timeout(const Duration(seconds: 15));

        if (_disposed) throw StateError('Search session closed');
        _lastSearchList = results;
        _preferredStrategy = idx;

        return _encodeResults(results);
      } catch (e) {
        if (_disposed) rethrow;
        lastError = e;
        _disposeClient();
        if (attempt < _strategies.length - 1) {
          await Future.delayed(const Duration(milliseconds: 300));
        }
        continue;
      }
    }

    throw Exception('All search strategies failed: $lastError');
  }

  /// Load the next page of search results. Returns null if no more pages.
  /// IMPORTANT: We must reuse the existing `_yt` instance because
  /// `VideoSearchList.nextPage()` is tied to the client that created it.
  Future<String?> loadMoreResults() async {
    if (_disposed || _lastSearchList == null || _yt == null) return null;

    try {
      // DO NOT call _getClient — it would destroy the current client
      // and invalidate _lastSearchList.
      final nextPage = await _lastSearchList!.nextPage().timeout(
        const Duration(seconds: 15),
      );

      if (_disposed) return null;
      if (nextPage == null || nextPage.isEmpty) {
        _lastSearchList = null; // no more pages
        return null;
      }

      _lastSearchList = nextPage;
      return _encodeResults(nextPage);
    } catch (_) {
      // Pagination failed — don't dispose the client, user can retry
      rethrow;
    }
  }

  /// Whether there might be more results to load.
  bool get hasMoreResults => _lastSearchList != null;

  /// Prefer audio-only MP4/AAC: native decoding, seeking and honest .m4a files.
  Future<({Uri uri, int size})> getAudioStream(String videoId) async {
    // A proxy-resolved media URL can be tied to the proxy IP. Always try direct.
    const preferredStrategy = 0;

    for (var attempt = 0; attempt < _strategies.length; attempt++) {
      if (_disposed) throw StateError('Audio session closed');
      final idx = (preferredStrategy + attempt) % _strategies.length;
      try {
        final yt = _getClient(idx);
        final manifest = await yt.videos.streamsClient
            .getManifest(videoId, ytClients: [audioClient])
            .timeout(const Duration(seconds: 18));

        // Never download video frames just to play music.
        final audioStreams =
            manifest.audioOnly.where((s) => s.container.name == 'mp4').toList();
        if (audioStreams.isNotEmpty) {
          audioStreams.sort(
            (a, b) =>
                b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
          );
          final audio = audioStreams.first;
          if (_disposed) throw StateError('Audio session closed');
          return (uri: audio.url, size: audio.size.totalBytes);
        }

        throw StateError('No compatible audio-only stream available');
      } catch (_) {
        if (_disposed) rethrow;
        _disposeClient();
        if (attempt < _strategies.length - 1) {
          await Future.delayed(const Duration(milliseconds: 300));
        }
        continue;
      }
    }

    // Signed media URLs and provider details must not reach UI/logs.
    throw StateError('Audio is unavailable. Check your connection and retry.');
  }

  void dispose() {
    _disposed = true;
    _lastSearchList = null;
    _disposeClient();
  }

  /* ------------------------------------------------------------------ */
  /*  internal helpers                                                   */
  /* ------------------------------------------------------------------ */

  String _encodeResults(List<Video> results) {
    final filtered = results.where((v) => v.duration != null).toList();
    final jsonResults =
        filtered
            .map(
              (v) => {
                'videoId': v.id.value,
                'title': v.title,
                'thumbnail': v.thumbnails.mediumResUrl,
                'duration': _formatDuration(v.duration!),
                'channelTitle': v.author,
              },
            )
            .toList();
    return jsonEncode({'results': jsonResults});
  }

  YoutubeExplode _getClient(int strategyIndex) {
    if (_disposed) throw StateError('Search session closed');
    _disposeClient();
    final gateway = _strategies[strategyIndex];
    if (gateway == null) {
      _yt = YoutubeExplode();
    } else {
      _yt = YoutubeExplode(
        httpClient: YoutubeHttpClient(ScrapingAntClient(_proxyKey)),
      );
    }
    return _yt!;
  }

  void _disposeClient() {
    try {
      _yt?.close();
    } catch (_) {}
    _yt = null;
  }

  String _formatDuration(Duration d) =>
      '${d.inMinutes.remainder(60).toString().padLeft(2, '0')}:'
      '${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';
}
