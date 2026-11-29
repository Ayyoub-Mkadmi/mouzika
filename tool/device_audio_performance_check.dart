// Explicit benchmark: bypass saved songs without modifying the user's library.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:mouzika/main.dart' as app;
import 'package:mouzika/backend/youtube_service.dart';
import 'package:mouzika/services/audio_player_manager.dart';
import 'package:mouzika/services/audio_file_cache.dart';
import 'package:mouzika/services/auto_play_service.dart';
import 'package:mouzika/services/ranged_audio_source.dart';

Future<void> main() async {
  await app.main();
  AutoPlayService().isEnabled = false;
  final manager = AudioPlayerManager();
  final player = manager.audioPlayer;
  final temp = await (await getTemporaryDirectory()).createTemp('audio-perf-');
  try {
    for (final concurrency in [1, 3]) {
      final service = YouTubeService();
      final timer = Stopwatch()..start();
      final report = <String, dynamic>{'concurrency': concurrency};
      try {
        final audio = await service.getAudioStream('a5uQMwRMHcs');
        report['metadata_ms'] = timer.elapsedMilliseconds;
        await manager.setAudioSource(
          RangedAudioSource(
            audio.uri,
            audio.size,
            tag: const MediaItem(
              id: 'performance-check',
              title: 'Mouzika performance check',
            ),
          ),
        );
        report['ready_ms'] = timer.elapsedMilliseconds;
        manager.play();
        await Future<void>.delayed(const Duration(seconds: 2));
        if (player.position < const Duration(seconds: 1))
          throw StateError('No playback');
        await player.seek(const Duration(seconds: 120));
        await Future<void>.delayed(const Duration(seconds: 2));
        if (player.position < const Duration(seconds: 121))
          throw StateError('Seek failed');
        await player.stop();
        debugPrint(
          'MOUZIKA_PERF ${jsonEncode({...report, 'stage': 'playback passed'})}',
        );
        final cache = AudioFileCache(Directory('${temp.path}/$concurrency'));
        timer.reset();
        final file = await cache.resolve(
          'benchmark',
          audio.uri,
          extension: 'm4a',
          expectedLength: audio.size,
          audioStream: AudioRangeReader().read(
            audio.uri,
            audio.size,
            parallelism: concurrency,
          ),
        );
        report['transfer_ms'] = timer.elapsedMilliseconds;
        report['bytes'] = await file.length();
        if (report['bytes'] != audio.size) throw StateError('Length mismatch');
        await manager.setAudioSource(
          AudioSource.uri(
            file.uri,
            tag: const MediaItem(
              id: 'performance-local',
              title: 'Saved audio check',
            ),
          ),
        );
        manager.play();
        await Future<void>.delayed(const Duration(seconds: 2));
        if (player.position < const Duration(seconds: 1))
          throw StateError('Saved playback failed');
        await player.seek(const Duration(seconds: 120));
        await Future<void>.delayed(const Duration(seconds: 2));
        if (player.position < const Duration(seconds: 121))
          throw StateError('Saved seek failed');
        debugPrint(
          'MOUZIKA_PERF ${jsonEncode({...report, 'result': 'passed'})}',
        );
      } catch (e) {
        debugPrint(
          'MOUZIKA_PERF ${jsonEncode({...report, 'result': 'failed', 'type': '${e.runtimeType}'})}',
        );
      } finally {
        await player.stop();
        service.dispose();
      }
    }
  } finally {
    await player.stop();
    AutoPlayService().isEnabled = true;
    // Only the unique benchmark directory created above; no library files.
    await temp.delete(recursive: true);
  }
}
