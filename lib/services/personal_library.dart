import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/track_id.dart';
import '../models/video_result.dart';

/// Local, durable user collections. Metadata is retained for offline display.
class PersonalLibrary {
  PersonalLibrary._();
  static final instance = PersonalLibrary._();
  static const _likesKey = 'liked_tracks_v1';
  final ValueNotifier<int> revision = ValueNotifier(0);
  Future<void> _tail = Future.value();
  Map<String, VideoResult>? _likes;

  Future<Map<String, VideoResult>> _read() async {
    if (_likes != null) return _likes!;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_likesKey);
    if (raw == null) return _likes = {};
    try {
      final json = Map<String, dynamic>.from(jsonDecode(raw));
      return _likes = json.map(
        (id, value) => MapEntry(
          id,
          VideoResult.fromJson(Map<String, dynamic>.from(value)),
        ),
      );
    } catch (error) {
      debugPrint('Liked tracks unreadable: $error');
      await prefs.setString('liked_tracks_corrupt_backup', raw);
      return _likes = {};
    }
  }

  Future<List<VideoResult>> likedTracks() async =>
      (await _read()).values.toList();

  bool isLiked(String videoId) =>
      _likes?.containsKey(TrackId.youtube(videoId).value) ?? false;

  Future<bool> toggleLike(VideoResult video) {
    final result = _tail.then((_) async {
      final current = await _read();
      final next = Map<String, VideoResult>.from(current);
      final id = TrackId.youtube(video.videoId).value;
      final liked = !next.containsKey(id);
      if (liked) {
        next[id] = video;
      } else {
        next.remove(id);
      }
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(
        _likesKey,
        jsonEncode(next.map((key, value) => MapEntry(key, value.toJson()))),
      )) {
        throw StateError('Could not save liked tracks');
      }
      _likes = next;
      revision.value++;
      return liked;
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }
}
