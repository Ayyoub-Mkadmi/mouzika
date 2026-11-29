import 'dart:io';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import '../backend/youtube_service.dart';
import '../models/track.dart';
import 'audio_file_cache.dart';
import 'ranged_audio_source.dart';
import 'listening_history.dart';
import 'package:just_audio/just_audio.dart';

/// Playback resolves a URI; only explicit downloads wait for complete files.
class StreamResolver {
  static AudioFileCache? _cache;
  static final _urls =
      <String, ({({Uri uri, int size}) audio, DateTime created})>{};
  static final _pending = <String, Future<({Uri uri, int size})>>{};
  static Future<AudioFileCache> _audioCache() async {
    if (_cache != null) return _cache!;
    final temporary = await getTemporaryDirectory();
    // Assign after the await so concurrent first calls share the same cache.
    return _cache ??= AudioFileCache(
      Directory('${temporary.path}/mouzika_audio_v3'),
    );
  }

  static Future<File?> _local(String id) async {
    if (!RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(id)) {
      throw ArgumentError('Invalid video identifier');
    }
    if (Hive.isBoxOpen('tracks')) {
      final track = Hive.box<Track>('tracks').get(id);
      if (track != null) {
        final file = File(track.mp3Path);
        if (await AudioFileCache.isValidAudio(file)) return file;
      }
    }
    final cache = await _audioCache();
    final history = await ListeningHistory.instance.offlineFile(id);
    if (history != null) return history;
    final file = File('${cache.directory.path}/$id.m4a');
    return await AudioFileCache.isValidAudio(file) ? file : null;
  }

  static Future<Uri> playbackUri(String id) async {
    final local = await _local(id);
    return local?.uri ?? (await _remote(id)).uri;
  }

  static Future<AudioSource> playbackSource(String id, {dynamic tag}) async {
    final local = await _local(id);
    if (local != null) return AudioSource.uri(local.uri, tag: tag);
    final audio = await _remote(id);
    return RangedAudioSource(audio.uri, audio.size, tag: tag);
  }

  static void invalidate(String id) => _urls.remove(id);
  static Future<({Uri uri, int size})> _remote(String id) async {
    final cached = _urls[id];
    if (cached != null &&
        DateTime.now().difference(cached.created) <
            const Duration(minutes: 2)) {
      return cached.audio;
    }
    final pending = _pending[id];
    if (pending != null) return pending;
    final future = _resolveRemote(id);
    _pending[id] = future;
    try {
      return await future;
    } finally {
      _pending.remove(id);
    }
  }

  static Future<({Uri uri, int size})> _resolveRemote(String id) async {
    final service = YouTubeService();
    try {
      final audio = await service.getAudioStream(id);
      if (_urls.length >= 24) {
        final oldest = _urls.keys.first;
        _urls.remove(oldest);
      }
      _urls[id] = (audio: audio, created: DateTime.now());
      return audio;
    } finally {
      service.dispose();
    }
  }

  static Future<File> resolve(
    String id, {
    void Function(double)? onProgress,
  }) async {
    final local = await _local(id);
    if (local != null) {
      onProgress?.call(1);
      return local;
    }
    final cache = await _audioCache();
    // Reuse a recent playback URL; refresh once only if the source rejects it.
    for (var attempt = 0; ; attempt++) {
      try {
        final audio = await _remote(id);
        final file = await cache.resolve(
          id,
          audio.uri,
          audioStream: AudioRangeReader().read(
            audio.uri,
            audio.size,
            parallelism: 3,
          ),
          expectedLength: audio.size,
          extension: 'm4a',
          onProgress: onProgress,
        );
        await ListeningHistory.instance.retain(id, file);
        return file;
      } on AudioRangeException catch (error) {
        invalidate(id);
        if (attempt == 1 || ![403, 404, 410].contains(error.status)) rethrow;
      }
    }
  }
}
