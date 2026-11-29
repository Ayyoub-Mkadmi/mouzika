import 'dart:async';
import 'dart:io';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import '../backend/youtube_service.dart';
import '../models/track.dart';
import '../models/playback_source.dart';
import 'audio_file_cache.dart';
import 'audio_storage_manager.dart';
import 'ranged_audio_source.dart';
import 'listening_history.dart';
import 'package:just_audio/just_audio.dart';

/// Playback resolves a URI; only explicit downloads wait for complete files.
class StreamResolver {
  static AudioFileCache? _cache;
  static final _urls =
      <String, ({({Uri uri, int size}) audio, DateTime created})>{};
  static final _pending = <String, Future<({Uri uri, int size})>>{};
  static final _pendingFiles = <String, Future<File>>{};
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

  static AudioSource deferredSource(PlaybackSource source, {dynamic tag}) =>
      DeferredAudioSource(
        resolve: () => location(source),
        onExpired: () => invalidate(source.video.videoId),
        tag: tag,
      );

  static Future<PlaybackLocation> location(PlaybackSource source) async {
    if (source.id.value.startsWith('youtube:')) {
      final id = source.video.videoId;
      final downloaded = await _local(id);
      if (downloaded != null) return PlaybackLocation.fromFile(downloaded);
      if (source.localPath != null) {
        final file = File(source.localPath!);
        if (await AudioFileCache.isValidAudio(file)) {
          return PlaybackLocation.fromFile(file);
        }
      }
      final remote = await _remote(id);
      return PlaybackLocation.remote(remote.uri, remote.size);
    }
    if (source.localPath != null) {
      final file = File(source.localPath!);
      if (await AudioFileCache.isValidAudio(file)) {
        return PlaybackLocation.fromFile(file);
      }
    }
    throw FileSystemException('Local audio unavailable', source.localPath);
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

  static Future<File> resolve(String id, {void Function(double)? onProgress}) {
    final pending = _pendingFiles[id];
    if (pending != null) return pending;
    final future = _resolveFile(id, onProgress: onProgress);
    _pendingFiles[id] = future;
    return future.whenComplete(() {
      if (identical(_pendingFiles[id], future)) _pendingFiles.remove(id);
    });
  }

  static Future<File> _resolveFile(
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
        final storage = await AudioStorageManager.instance;
        final reservation = await storage.reserve(id, audio.size);
        File file;
        try {
          file = await cache.resolve(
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
            reservation: reservation,
          );
        } finally {
          await reservation.release();
        }
        try {
          await ListeningHistory.instance.retain(id, file);
        } on CacheCapacityException {
          // The completed temporary file is still usable for this download.
        }
        return await ListeningHistory.instance.offlineFile(id) ?? file;
      } on AudioRangeException catch (error) {
        invalidate(id);
        if (attempt == 1 || ![403, 404, 410].contains(error.status)) rethrow;
      }
    }
  }
}

class PlaybackLocation {
  const PlaybackLocation._({this.file, this.uri, required this.size});
  final File? file;
  final Uri? uri;
  final int size;
  static Future<PlaybackLocation> fromFile(File file) async =>
      PlaybackLocation._(file: file, size: await file.length());
  static PlaybackLocation remote(Uri uri, int size) =>
      PlaybackLocation._(uri: uri, size: size);
}

/// Defers location selection until the player requests bytes for this entry.
class DeferredAudioSource extends StreamAudioSource {
  DeferredAudioSource({
    required this.resolve,
    required this.onExpired,
    this.readRemote,
    super.tag,
  });
  final Future<PlaybackLocation> Function() resolve;
  final void Function() onExpired;
  final Stream<List<int>> Function(Uri, int, int, int)? readRemote;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final location = await _resolveWithRetry();
    final offset = start ?? 0;
    final limit = end ?? location.size;
    if (offset < 0 || limit > location.size || offset > limit) {
      throw RangeError('Invalid playback range');
    }
    return StreamAudioResponse(
      sourceLength: location.size,
      contentLength: limit - offset,
      offset: offset,
      contentType:
          location.file?.path.endsWith('.mp3') == true
              ? 'audio/mpeg'
              : 'audio/mp4',
      stream: _read(location, offset, limit),
    );
  }

  Future<PlaybackLocation> _resolveWithRetry() async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await resolve();
      } catch (error) {
        if (attempt > 0 || !_isTransient(error)) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    }
  }

  bool _isTransient(Object error) =>
      error is SocketException ||
      error is TimeoutException ||
      error is HttpException ||
      error is AudioRangeException &&
          [403, 404, 410, 429, 500, 502, 503, 504].contains(error.status);

  Stream<List<int>> _read(
    PlaybackLocation location,
    int start,
    int end,
  ) async* {
    if (location.file != null) {
      yield* location.file!.openRead(start, end);
      return;
    }
    var current = location;
    var offset = start;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final stream =
            readRemote?.call(current.uri!, current.size, offset, end) ??
            AudioRangeReader().read(
              current.uri!,
              current.size,
              start: offset,
              end: end,
            );
        await for (final bytes in stream) {
          offset += bytes.length;
          yield bytes;
        }
        return;
      } catch (error) {
        if (attempt > 0 || !_isTransient(error)) rethrow;
        onExpired();
        final refreshed = await _resolveWithRetry();
        if (refreshed.size != location.size || refreshed.uri == null) {
          throw const FormatException('Audio source changed during playback');
        }
        current = refreshed;
      }
    }
  }
}
