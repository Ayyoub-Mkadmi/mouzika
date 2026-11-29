import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import '../models/track.dart';
import '../models/video_result.dart';
import 'audio_file_cache.dart';
import 'audio_player_manager.dart';

class ListeningHistory {
  ListeningHistory._();
  static final instance = ListeningHistory._();
  static const maxBytes = 500 * 1024 * 1024;
  static const maxOfflineSongs = 10;
  static const _boxName = 'listening_history_v1';
  static const _cacheFolder = 'listening_history_audio_v1';
  final ValueNotifier<int> revision = ValueNotifier(0);
  Future<void> _tail = Future.value();
  Future<Box<String>>? _opening;
  Directory? _directory;
  final Set<String> _pending = {};
  StreamSubscription<int?>? _indexSub;
  StreamSubscription<SequenceState?>? _sequenceSub;

  Future<Box<String>> _box() => _opening ??= Hive.openBox<String>(_boxName);
  Future<Directory> _dir() async =>
      _directory ??= Directory(
        '${(await getApplicationSupportDirectory()).path}/$_cacheFolder',
      );
  static bool _validId(String id) =>
      RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(id);
  String? _activeId() {
    final tag =
        AudioPlayerManager().audioPlayer.sequenceState.currentSource?.tag;
    if (tag is! MediaItem) return null;
    try {
      final id = tag.id;
      return _validId(id) ? id : null;
    } catch (_) {
      return null;
    }
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<void> initialize() async {
    await _box();
    final player = AudioPlayerManager().audioPlayer;
    _indexSub ??= player.currentIndexStream.listen((_) => _recordCurrent());
    _sequenceSub ??= player.sequenceStateStream.listen((_) => _recordCurrent());
    await _serial(_reconcile);
  }

  void _recordCurrent() {
    final player = AudioPlayerManager().audioPlayer;
    if (!player.playing) return;
    final tag = player.sequenceState.currentSource?.tag;
    if (tag is! MediaItem) return;
    try {
      final id = tag.id;
      if (!_validId(id)) return;
      final title = tag.title;
      final artist = tag.artist ?? '';
      final art = tag.artUri?.toString() ?? '';
      unawaited(
        record(
          VideoResult(
            videoId: id,
            title: title,
            thumbnailUrl: art,
            duration: '',
            channelTitle: artist,
          ),
        ),
      );
    } catch (_) {}
  }

  Future<void> recordCurrent() async => _recordCurrent();

  Future<void> record(VideoResult video) async {
    if (!_validId(video.videoId)) return;
    await _serial(() async {
      final box = await _box();
      final previous = box.get(video.videoId);
      String? previousArt;
      if (previous != null) {
        try {
          previousArt =
              (jsonDecode(previous) as Map<String, dynamic>)['thumbnail']
                  as String?;
        } catch (_) {}
      }
      final cover =
          video.thumbnailUrl.isNotEmpty &&
                  !video.thumbnailUrl.startsWith('file:')
              ? video.thumbnailUrl
              : (previousArt?.isNotEmpty == true
                  ? previousArt!
                  : 'https://i.ytimg.com/vi/${video.videoId}/mqdefault.jpg');
      await box.put(
        video.videoId,
        jsonEncode({
          'videoId': video.videoId,
          'title': video.title,
          'thumbnail': cover,
          'duration': video.duration,
          'channelTitle': video.channelTitle,
          'playedAt': DateTime.now().millisecondsSinceEpoch,
        }),
      );
      revision.value++;
    });
  }

  Future<List<VideoResult>> entries() async {
    final box = await _box();
    final rows = <(int, VideoResult)>[];
    for (final raw in box.values) {
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        rows.add((
          (data['playedAt'] as num).toInt(),
          VideoResult.fromJson(data),
        ));
      } catch (_) {}
    }
    rows.sort((a, b) => b.$1.compareTo(a.$1));
    return rows.map((row) => row.$2).toList();
  }

  Future<File?> offlineFile(String id) async {
    if (!_validId(id)) return null;
    if (Hive.isBoxOpen('tracks')) {
      final track = Hive.box<Track>('tracks').get(id);
      if (track != null &&
          await AudioFileCache.isValidAudio(File(track.mp3Path)))
        return File(track.mp3Path);
    }
    final file = File('${(await _dir()).path}/$id.m4a');
    return await AudioFileCache.isValidAudio(file) ? file : null;
  }

  Future<void> retain(String id, File completed) async {
    if (!_validId(id) ||
        _pending.contains(id) ||
        !await AudioFileCache.isValidAudio(completed))
      return;
    _pending.add(id);
    try {
      await _serial(() async {
        final dir = await _dir();
        await dir.create(recursive: true);
        final target = File('${dir.path}/$id.m4a');
        if (completed.path != target.path) {
          final partial = File('${target.path}.part');
          try {
            await completed.copy(partial.path);
            if (await target.exists()) await target.delete();
            await partial.rename(target.path);
          } finally {
            if (await partial.exists()) await partial.delete();
          }
        }
        await _reconcile();
        revision.value++;
      });
    } finally {
      _pending.remove(id);
      await _serial(_reconcile);
    }
  }

  Future<void> retainRecent() async {
    final entriesNow = await entries();
    for (final entry in entriesNow.take(maxOfflineSongs)) {
      if (await offlineFile(entry.videoId) != null) continue;
      final source = await _sourceForHistory(entry.videoId);
      if (source != null) await retain(entry.videoId, source);
    }
  }

  Future<File?> _sourceForHistory(String id) async {
    final cache = File(
      '${(await getTemporaryDirectory()).path}/mouzika_audio_v3/$id.m4a',
    );
    return await AudioFileCache.isValidAudio(cache) ? cache : null;
  }

  Future<void> _reconcile() async {
    final dir = await _dir();
    if (!await dir.exists()) return;
    final rows = await entries();
    final active = _activeId();
    final files =
        await dir
            .list(followLinks: false)
            .where((e) => e is File && e.path.endsWith('.m4a'))
            .cast<File>()
            .toList();
    final rank = {for (var i = 0; i < rows.length; i++) rows[i].videoId: i};
    final size = <String, int>{};
    var total = 0;
    for (final file in files) {
      final bytes = await file.length();
      size[file.path] = bytes;
      total += bytes;
    }
    files.sort((a, b) {
      final ai = a.uri.pathSegments.last.replaceFirst(RegExp(r'\.m4a$'), '');
      final bi = b.uri.pathSegments.last.replaceFirst(RegExp(r'\.m4a$'), '');
      return (rank[bi] ?? 999999).compareTo(rank[ai] ?? 999999);
    });
    for (final file in files) {
      if (total <= maxBytes) break;
      final id = file.uri.pathSegments.last.replaceFirst(RegExp(r'\.m4a$'), '');
      if (id == active || _pending.contains(id)) continue;
      final bytes = size[file.path] ?? 0;
      await file.delete();
      total -= bytes;
    }
    revision.value++;
  }
}
