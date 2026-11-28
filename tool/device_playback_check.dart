// Run explicitly with flutter run --profile -t tool/device_playback_check.dart.
// Uses the bundled audio fixture; never contacts the audio conversion provider.
import 'dart:async';
import 'dart:convert';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mouzika/main.dart' as app;
import 'package:mouzika/services/audio_player_manager.dart';

Future<void> main() async {
  await app.main();
  final manager = AudioPlayerManager();
  final player = manager.audioPlayer;
  final stopwatch = Stopwatch()..start();
  try {
    await manager.setAudioSource(
      AudioSource.asset(
        'assets/rihanna_diamonds.mp3',
        tag: const MediaItem(
          id: 'device-check',
          title: 'Mouzika playback check',
        ),
      ),
    );
    final readyMs = stopwatch.elapsedMilliseconds;
    manager.play();
    await Future<void>.delayed(const Duration(seconds: 3));
    if (!player.playing || player.position < const Duration(seconds: 1)) {
      throw StateError('Playback position did not advance');
    }
    await player.pause();
    final paused = player.position;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (player.playing ||
        (player.position - paused).abs() > const Duration(milliseconds: 100)) {
      throw StateError('Pause did not hold playback position');
    }
    await player.seek(const Duration(seconds: 20));
    manager.play();
    await Future<void>.delayed(const Duration(seconds: 2));
    if (player.position < const Duration(seconds: 21)) {
      throw StateError('Seek/resume failed');
    }
    debugPrint(
      'MOUZIKA_DEVICE_CHECK ${jsonEncode({
        'result': 'passed',
        'source_ready_ms': readyMs,
        'playing': player.playing,
        'position_ms': player.position.inMilliseconds,
        'checks': ['bundled source load', 'position advances', 'pause', 'seek', 'resume'],
      })}',
    );
    // Leave playing so background controls can be checked, then stop safely.
    await Future<void>.delayed(const Duration(seconds: 45));
  } catch (error) {
    debugPrint(
      'MOUZIKA_DEVICE_CHECK ${jsonEncode({'result': 'failed', 'error': '$error'})}',
    );
  } finally {
    await player.pause();
  }
}
