import 'dart:io';
import 'package:hive/hive.dart';
import '../models/track.dart';
import 'audio_file_cache.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Resolves a video ID into a locally-cached audio file.
///
/// Uses the same RapidAPI YouTube-to-MP3 service that the download feature
/// uses, with streamed download for progress reporting and caching.
class StreamResolver {
  static Directory? _cacheDir;

  static const String _apiKeyPrefKey = 'rapidApiKey';
  static const String _defaultApiKey =
      '30f0a8d6e4msh13d82afdd7da410p195c0ejsn41d7f2805fb1';
  static const String _rapidApiHost =
      'youtube-mp3-audio-video-downloader.p.rapidapi.com';
  static const String _baseUrl =
      'https://youtube-mp3-audio-video-downloader.p.rapidapi.com/download-mp3/';

  static AudioFileCache? _cache;

  static Future<File> resolve(
    String videoId, {
    void Function(double progress)? onProgress,
  }) async {
    // Saved downloads are the fastest source and work without a network.
    if (Hive.isBoxOpen('tracks')) {
      final track = Hive.box<Track>('tracks').get(videoId);
      if (track != null) {
        final local = File(track.mp3Path);
        if (await AudioFileCache.isValidAudio(local)) {
          onProgress?.call(1);
          return local;
        }
      }
    }
    _cacheDir ??= await getTemporaryDirectory();
    _cache ??= AudioFileCache(Directory('${_cacheDir!.path}/mouzika_audio_v2'));
    final prefs = await SharedPreferences.getInstance();
    final savedKey = prefs.getString(_apiKeyPrefKey)?.trim() ?? '';
    return _cache!.resolve(
      videoId,
      Uri.parse('$_baseUrl$videoId?quality=low'),
      headers: {
        'x-rapidapi-key': savedKey.isEmpty ? _defaultApiKey : savedKey,
        'x-rapidapi-host': _rapidApiHost,
      },
      onProgress: onProgress,
    );
  }
}
