// Explicit diagnostic entrypoint. Downloads one track into the user's library.
// Restore lib/main.dart after running. Logs timings, never signed URLs or keys.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:mouzika/main.dart' as app;
import 'package:mouzika/models/track.dart';
import 'package:mouzika/models/video_result.dart';
import 'package:mouzika/services/auto_play_service.dart';
import 'package:mouzika/services/audio_player_manager.dart';
import 'package:mouzika/services/downloader.dart';
import 'package:mouzika/services/stream_resolver.dart';

Future<void> main() async {
  await app.main();
  final autoplay = AutoPlayService()..isEnabled = false;
  final player = AudioPlayerManager().audioPlayer;
  final video = VideoResult(
    videoId: 'a5uQMwRMHcs',
    title: 'Daft Punk - Instant Crush',
    thumbnailUrl: 'https://i.ytimg.com/vi/a5uQMwRMHcs/mqdefault.jpg',
    duration: '5:40',
    channelTitle: 'Daft Punk',
  );
  final timer = Stopwatch()..start();
  final report = <String, dynamic>{};
  try {
    final uri = await StreamResolver.playbackUri(video.videoId);
    report['resolve_ms'] = timer.elapsedMilliseconds;
    report['source'] = uri.scheme;
    await autoplay.startSession(video).timeout(const Duration(seconds: 45));
    report['ready_ms'] = timer.elapsedMilliseconds;
    await Future<void>.delayed(const Duration(seconds: 3));
    if (!player.playing || player.position < const Duration(seconds: 1))
      throw StateError('No playback advancement');
    await player.seek(const Duration(seconds: 120));
    await Future<void>.delayed(const Duration(seconds: 2));
    if (player.position < const Duration(seconds: 121))
      throw StateError('Remote seek failed');
    await player.pause();
    debugPrint(
      'MOUZIKA_REMOTE_CHECK ${jsonEncode({...report, 'stage': 'stream and seek passed'})}',
    );
    timer.reset();
    String? failure;
    final saved = await Downloader.downloadAndStore(
      video,
      onError: (e) => failure = e,
    );
    report['download_ms'] = timer.elapsedMilliseconds;
    if (!saved) throw StateError(failure ?? 'Download failed');
    final track = Hive.box<Track>('tracks').get(video.videoId)!;
    report['saved_bytes'] = await File(track.mp3Path).length();
    final local = await StreamResolver.playbackUri(video.videoId);
    if (local.scheme != 'file') throw StateError('Download not reused');
    timer.reset();
    await autoplay.startSession(video);
    report['local_ready_ms'] = timer.elapsedMilliseconds;
    await Future<void>.delayed(const Duration(seconds: 2));
    if (player.position < const Duration(seconds: 1))
      throw StateError('Local playback failed');
    debugPrint(
      'MOUZIKA_REMOTE_CHECK ${jsonEncode({...report, 'result': 'passed'})}',
    );
  } catch (error) {
    debugPrint(
      'MOUZIKA_REMOTE_CHECK ${jsonEncode({...report, 'result': 'failed', 'error_type': '${error.runtimeType}'})}',
    );
  } finally {
    await player.pause();
    autoplay.isEnabled = true;
  }
}
