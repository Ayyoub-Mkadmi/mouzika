import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mouzika/services/ranged_audio_source.dart';
import 'package:mouzika/services/stream_resolver.dart';

void main() {
  test(
    'queued remote source resolves when requested and refreshes a 403 once',
    () async {
      var resolves = 0;
      var expired = 0;
      final source = DeferredAudioSource(
        resolve:
            () async => PlaybackLocation.remote(
              Uri.parse('https://example.test/${++resolves}'),
              4,
            ),
        onExpired: () => expired++,
        readRemote: (uri, size, start, end) async* {
          if (uri.path == '/1') throw const AudioRangeException(403);
          yield [1, 2, 3, 4].sublist(start, end);
        },
      );
      final response = await source.request();
      expect(await response.stream.expand((bytes) => bytes).toList(), [
        1,
        2,
        3,
        4,
      ]);
      expect(resolves, 2);
      expect(expired, 1);
    },
  );

  test('local source is read without remote resolution', () async {
    final dir = await Directory.systemTemp.createTemp('mouzika-deferred-');
    final file = File('${dir.path}/song.m4a');
    await file.writeAsBytes([1, 2, 3, 4]);
    final source = DeferredAudioSource(
      resolve: () => PlaybackLocation.fromFile(file),
      onExpired: () => fail('local file must not expire remotely'),
    );
    final response = await source.request(1, 3);
    expect(await response.stream.expand((bytes) => bytes).toList(), [2, 3]);
    await dir.delete(recursive: true);
  });

  test('transient resolution failure retries once', () async {
    var attempts = 0;
    final source = DeferredAudioSource(
      resolve: () async {
        if (++attempts == 1) throw const SocketException('offline');
        return PlaybackLocation.remote(
          Uri.parse('https://example.test/audio'),
          2,
        );
      },
      onExpired: () {},
      readRemote: (uri, size, start, end) async* {
        yield [1, 2];
      },
    );
    final response = await source.request();
    expect(await response.stream.expand((bytes) => bytes).toList(), [1, 2]);
    expect(attempts, 2);
  });

  test(
    'expired URL during playback continues from the last delivered byte',
    () async {
      var resolves = 0;
      final source = DeferredAudioSource(
        resolve:
            () async => PlaybackLocation.remote(
              Uri.parse('https://example.test/${++resolves}'),
              4,
            ),
        onExpired: () {},
        readRemote: (uri, size, start, end) async* {
          if (uri.path == '/1') {
            yield [1, 2];
            throw const AudioRangeException(403);
          }
          yield [1, 2, 3, 4].sublist(start, end);
        },
      );
      final response = await source.request();
      expect(await response.stream.expand((bytes) => bytes).toList(), [
        1,
        2,
        3,
        4,
      ]);
      expect(resolves, 2);
    },
  );

  test('permanent failure is not retried indefinitely', () async {
    var attempts = 0;
    final source = DeferredAudioSource(
      resolve: () async {
        attempts++;
        throw const FormatException('track unavailable');
      },
      onExpired: () {},
    );
    await expectLater(source.request(), throwsFormatException);
    expect(attempts, 1);
  });
}
