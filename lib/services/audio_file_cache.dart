import 'dart:io';
import 'package:http/http.dart' as http;
import 'audio_storage_manager.dart';

/// Only completed, validated transfers are published under a playable filename.
/// Use a versioned directory so older, potentially partial cache files are ignored.
class AudioFileCache {
  AudioFileCache(this.directory, {http.Client Function()? clientFactory})
    : _clientFactory = clientFactory ?? http.Client.new;

  final Directory directory;
  final http.Client Function() _clientFactory;
  final Map<String, _PendingAudio> _pending = {};

  Future<File> resolve(
    String id,
    Uri url, {
    Map<String, String> headers = const {},
    String extension = 'mp3',
    Stream<List<int>>? audioStream,
    int? expectedLength,
    void Function(double)? onProgress,
    AudioReservation? reservation,
  }) async {
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) {
      throw ArgumentError.value(id, 'id', 'Invalid audio identifier');
    }
    if (!['mp3', 'm4a'].contains(extension)) {
      throw ArgumentError('Unsupported audio format');
    }
    final key = '$id.$extension';
    final existing = _pending[key];
    if (existing != null) {
      if (onProgress != null) {
        existing.listeners.add(onProgress);
        onProgress(existing.progress);
      }
      try {
        return await existing.result;
      } finally {
        existing.listeners.remove(onProgress);
      }
    }
    final pending = _PendingAudio();
    if (onProgress != null) pending.listeners.add(onProgress);
    _pending[key] = pending;
    pending.result = _resolve(
      key,
      url,
      headers,
      pending.report,
      audioStream,
      expectedLength,
      reservation,
    );
    try {
      return await pending.result;
    } finally {
      _pending.remove(key);
    }
  }

  Future<File> _resolve(
    String id,
    Uri url,
    Map<String, String> headers,
    void Function(double)? onProgress,
    Stream<List<int>>? audioStream,
    int? expectedLength,
    AudioReservation? reservation,
  ) async {
    await directory.create(recursive: true);
    final file = File('${directory.path}/$id');
    if (await isValidAudio(file)) {
      onProgress?.call(1);
      return file;
    }
    if (await file.exists()) await file.delete();
    final partial = File('${file.path}.part');
    final client = _clientFactory();
    try {
      onProgress?.call(0.05);
      final request = http.Request('GET', url)..headers.addAll(headers);
      final response =
          audioStream != null
              ? http.StreamedResponse(
                audioStream,
                200,
                contentLength: expectedLength,
              )
              : await client.send(request).timeout(const Duration(seconds: 45));
      if (response.statusCode != 200) {
        throw HttpException('Audio request failed (${response.statusCode})');
      }
      final type = response.headers['content-type']?.toLowerCase() ?? '';
      if (type.startsWith('text/') || type.contains('json')) {
        throw const FormatException('The source did not return audio');
      }
      var received = 0;
      final expected = response.contentLength;
      // addStream supplies backpressure and propagates stream/disk failures.
      final sink = partial.openWrite();
      try {
        await sink.addStream(
          response.stream.timeout(const Duration(seconds: 60)).map((chunk) {
            received += chunk.length;
            if (expected != null && received > expected) {
              throw const FormatException('Audio exceeds declared length');
            }
            if (expected != null && expected > 0) {
              onProgress?.call(
                (0.1 + 0.85 * received / expected).clamp(0.0, 0.95),
              );
            }
            return chunk;
          }),
        );
        await sink.flush();
      } catch (_) {
        // addStream may already close a failed sink. Preserve the original
        // network/disk error rather than masking it with a second close error.
        try {
          await sink.close();
        } catch (_) {}
        rethrow;
      }
      await sink.close();
      if ((expected != null && received != expected) ||
          !await isValidAudio(partial)) {
        throw const FormatException('Incomplete or invalid audio download');
      }
      await reservation?.adjust(received);
      final completed = await partial.rename(file.path);
      await reservation?.commit(completed);
      onProgress?.call(1);
      return completed;
    } finally {
      client.close();
      if (await partial.exists()) await partial.delete();
    }
  }

  /// Container signature check for MP3 or MP4/AAC, not decoder validation.
  static Future<bool> isValidAudio(File file) async {
    if (!await file.exists() || await file.length() < 1000) return false;
    final handle = await file.open();
    try {
      final bytes = await handle.read(12);
      return bytes.length >= 3 &&
          ((bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) ||
              (bytes[0] == 0xff && (bytes[1] & 0xe0) == 0xe0) ||
              (bytes.length >= 12 &&
                  bytes[4] == 0x66 &&
                  bytes[5] == 0x74 &&
                  bytes[6] == 0x79 &&
                  bytes[7] == 0x70));
    } finally {
      await handle.close();
    }
  }
}

class _PendingAudio {
  late final Future<File> result;
  double progress = 0;
  final Set<void Function(double)> listeners = {};

  void report(double value) {
    progress = value;
    for (final listener in listeners.toList()) {
      listener(value);
    }
  }
}
