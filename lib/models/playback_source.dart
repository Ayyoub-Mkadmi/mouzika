import 'dart:convert';
import 'dart:io';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'track.dart';
import 'track_id.dart';
import 'video_result.dart';

/// One logical song with replaceable playback locations.
class PlaybackSource {
  const PlaybackSource({required this.id, required this.video, this.localPath});
  final TrackId id;
  final VideoResult video;
  final String? localPath;

  factory PlaybackSource.remote(VideoResult video) =>
      PlaybackSource(id: TrackId.youtube(video.videoId), video: video);

  static Future<PlaybackSource> fromFile(File file) async {
    if (Hive.isBoxOpen('tracks')) {
      for (final track in Hive.box<Track>('tracks').values) {
        if (track.mp3Path != file.path || track.videoId.isEmpty) continue;
        return PlaybackSource(
          id: TrackId.youtube(track.videoId),
          localPath: file.path,
          video: VideoResult(
            videoId: track.videoId,
            title: track.title,
            thumbnailUrl:
                track.thumbPath.isNotEmpty
                    ? File(track.thumbPath).uri.toString()
                    : 'https://i.ytimg.com/vi/${track.videoId}/mqdefault.jpg',
            duration: track.duration,
          ),
        );
      }
    }
    final id = await LocalTrackIds.instance.forPath(file.path);
    return PlaybackSource(
      id: id,
      localPath: file.path,
      video: VideoResult(
        videoId: id.value,
        title: file.uri.pathSegments.last.replaceFirst(
          RegExp(r'\.(mp3|m4a)$', caseSensitive: false),
          '',
        ),
        thumbnailUrl: '',
        duration: '',
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id.value,
    'video': video.toJson(),
    if (localPath != null) 'localPath': localPath,
  };

  factory PlaybackSource.fromJson(Map<String, dynamic> data) {
    final video = VideoResult.fromJson(
      Map<String, dynamic>.from(data['video']),
    );
    final id =
        TrackId.parse(data['id'] as String? ?? '') ??
        TrackId.youtube(video.videoId);
    return PlaybackSource(
      id: id,
      video: video,
      localPath: data['localPath'] as String?,
    );
  }
}

/// Keeps IDs for local-only imports durable without changing the Hive adapter.
class LocalTrackIds {
  LocalTrackIds._();
  static final instance = LocalTrackIds._();
  Future<void> _tail = Future.value();
  static const _key = 'local_track_ids_v1';

  Future<TrackId> forPath(String path) {
    final result = _tail.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      final values =
          raw == null
              ? <String, String>{}
              : Map<String, String>.from(jsonDecode(raw));
      final existing = values[path];
      if (existing != null) return TrackId.parse(existing)!;
      final id = TrackId.newLocal();
      values[path] = id.value;
      if (!await prefs.setString(_key, jsonEncode(values))) {
        throw StateError('Could not persist local track identity');
      }
      return id;
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }
}
