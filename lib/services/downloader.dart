import 'dart:io';
import 'package:flutter/foundation.dart';

import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'stream_resolver.dart';
import '../models/video_result.dart';
import '../models/track.dart';

class Downloader {
  /// Downloads audio in its original container without MP3 conversion.
  /// [onProgress] reports 0.0 → 1.0 across the full pipeline:
  ///   0.0–0.7  = MP3 download
  ///   0.7–0.9  = Thumbnail download
  ///   0.9–1.0  = Saving to disk
  static Future<bool> downloadAndStore(
    VideoResult v, {
    void Function(double progress)? onProgress,
    void Function(String message)? onError,
  }) async {
    try {
      onProgress?.call(0.0);

      // ---------- MP3 download ----------
      onProgress?.call(0.05);
      final audioFile = await StreamResolver.resolve(
        v.videoId,
        onProgress: (value) => onProgress?.call(value * 0.7),
      );
      onProgress?.call(0.70);

      // ---------- Thumbnail download ----------
      Uint8List thumbBytes;
      try {
        thumbBytes = await http
            .readBytes(Uri.parse(v.thumbnailUrl))
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        // Thumbnail failure is non-critical — use empty bytes
        thumbBytes = Uint8List(0);
      }
      onProgress?.call(0.90);

      // ---------- File system ----------
      final docs = await getApplicationDocumentsDirectory();
      final mp3Dir = Directory('${docs.path}/mp3s');
      final imgDir = Directory('${docs.path}/thumbnails');
      if (!await mp3Dir.exists()) await mp3Dir.create(recursive: true);
      if (!await imgDir.exists()) await imgDir.create(recursive: true);

      final existing = Hive.box<Track>('tracks').get(v.videoId);
      // Preserve existing paths referenced by playlists. Stable IDs prevent two different songs with the same title colliding.
      final extension = audioFile.path.endsWith('.m4a') ? 'm4a' : 'mp3';
      final mp3Path =
          existing?.mp3Path ?? '${mp3Dir.path}/${v.videoId}.$extension';
      final imgPath = '${imgDir.path}/${v.videoId}.jpg';
      if (audioFile.path != mp3Path) {
        final partial = File('$mp3Path.part');
        try {
          await audioFile.copy(partial.path);
          await partial.rename(mp3Path);
        } finally {
          if (await partial.exists()) await partial.delete();
        }
      }
      if (thumbBytes.isNotEmpty) {
        try {
          await File(imgPath).writeAsBytes(thumbBytes);
        } catch (_) {
          thumbBytes = Uint8List(0);
        }
      }
      onProgress?.call(0.95);

      // ---------- Metadata ----------
      final box = Hive.box<Track>('tracks');
      await box.put(
        v.videoId,
        Track(
          videoId: v.videoId,
          title: v.title,
          mp3Path: mp3Path,
          thumbPath: thumbBytes.isNotEmpty ? imgPath : '',
          duration: v.duration,
        ),
      );
      onProgress?.call(1.0);
      return true;
    } catch (e) {
      debugPrint('MOUZIKA_DOWNLOAD_FAILURE type=${e.runtimeType}');
      onError?.call(
        e is FileSystemException
            ? 'Could not save audio. Check available storage and retry.'
            : 'Audio could not be downloaded. Check your connection or try another song.',
      );
      onProgress?.call(-1.0); // signal error
      return false;
    }
  }
}
