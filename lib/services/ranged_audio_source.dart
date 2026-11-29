import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';

/// Bounded requests: some sources reject whole-file or open-ended ranges.
class AudioRangeReader {
  AudioRangeReader({http.Client Function()? clientFactory})
    : _clientFactory = clientFactory ?? http.Client.new;
  final http.Client Function() _clientFactory;
  static const chunkSize = 256 * 1024;

  Stream<List<int>> read(
    Uri uri,
    int size, {
    int start = 0,
    int? end,
    int parallelism = 1,
  }) async* {
    final limit = end ?? size;
    if (start < 0 || limit > size || start > limit) {
      throw RangeError('Invalid audio range');
    }
    if (parallelism < 1 || parallelism > 3) {
      throw ArgumentError('Range concurrency must be between 1 and 3');
    }
    final client = _clientFactory();
    try {
      for (var offset = start; offset < limit;) {
        if (parallelism > 1) {
          // Complete only a bounded batch before publishing in byte order.
          // Future.wait observes every failure, including later ranges.
          final pending = <Future<List<int>>>[];
          for (var i = 0; i < parallelism && offset < limit; i++) {
            final last = min(offset + chunkSize, limit) - 1;
            pending.add(_bufferRange(client, uri, offset, last, size));
            offset = last + 1;
          }
          for (final bytes in await Future.wait(pending)) {
            yield bytes;
          }
          continue;
        }
        final last = min(offset + chunkSize, limit) - 1;
        final request = http.Request('GET', uri)
          ..headers.addAll(_headers(offset, last));
        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 15));
        if (response.statusCode != 206) {
          throw AudioRangeException(response.statusCode);
        }
        if (response.headers['content-range'] != 'bytes $offset-$last/$size') {
          throw const FormatException('Audio range unavailable or incomplete');
        }
        var received = 0;
        await for (final bytes in response.stream.timeout(
          const Duration(seconds: 15),
        )) {
          received += bytes.length;
          if (received > last - offset + 1) {
            throw const FormatException(
              'Audio range exceeds its declared size',
            );
          }
          yield bytes;
        }
        if (received != last - offset + 1) {
          throw const FormatException('Incomplete audio range');
        }
        offset = last + 1;
      }
    } finally {
      client.close();
    }
  }

  Map<String, String> _headers(int start, int last) => {
    'Range': 'bytes=$start-$last',
    'User-Agent': 'Mozilla/5.0',
  };

  Future<List<int>> _bufferRange(
    http.Client client,
    Uri uri,
    int start,
    int last,
    int size,
  ) async {
    final response = await client
        .get(uri, headers: _headers(start, last))
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 206) {
      throw AudioRangeException(response.statusCode);
    }
    if (response.headers['content-range'] != 'bytes $start-$last/$size' ||
        response.bodyBytes.length != last - start + 1) {
      throw const FormatException('Audio range unavailable or incomplete');
    }
    return response.bodyBytes;
  }
}

class AudioRangeException implements Exception {
  const AudioRangeException(this.status);
  final int status;
  @override
  String toString() => 'Audio source unavailable ($status)';
}

class RangedAudioSource extends StreamAudioSource {
  RangedAudioSource(this.uri, this.size, {super.tag});
  final Uri uri;
  final int size;
  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final offset = start ?? 0;
    final limit = end ?? size;
    return StreamAudioResponse(
      sourceLength: size,
      contentLength: limit - offset,
      offset: offset,
      stream: AudioRangeReader().read(uri, size, start: offset, end: limit),
      contentType: 'audio/mp4',
    );
  }
}
