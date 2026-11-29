import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mouzika/services/ranged_audio_source.dart';

void main() {
  test('a failed concurrent range prevents publication of its batch', () async {
    var calls = 0;
    final emitted = <List<int>>[];
    final reader = AudioRangeReader(
      clientFactory:
          () => MockClient((request) async {
            calls++;
            await Future<void>.delayed(const Duration(milliseconds: 1));
            return http.Response('', 403);
          }),
    );
    await expectLater(
      reader
          .read(
            Uri.parse('https://example.com/audio'),
            3 * AudioRangeReader.chunkSize,
            parallelism: 3,
          )
          .map((bytes) {
            emitted.add(bytes);
            return bytes;
          })
          .drain<void>(),
      throwsA(isA<AudioRangeException>()),
    );
    expect(calls, 3);
    expect(emitted, isEmpty);
  });
  test(
    'playback receives first bytes without waiting for a complete range',
    () async {
      final body = StreamController<List<int>>();
      final client = _StreamingClient(body.stream);
      final reader = AudioRangeReader(clientFactory: () => client);
      final iterator = StreamIterator(
        reader.read(Uri.parse('https://example.com/audio'), 10),
      );
      final first = iterator.moveNext();
      body.add([1, 2]);
      expect(await first.timeout(const Duration(seconds: 2)), isTrue);
      expect(iterator.current, [1, 2]);
      body.add(List.filled(8, 3));
      unawaited(body.close());
      expect(await iterator.moveNext(), isTrue);
      expect(iterator.current.length, 8);
      expect(await iterator.moveNext(), isFalse);
      expect(client.closed, isTrue);
    },
  );

  test('parallel transfers remain bounded and publish in byte order', () async {
    var active = 0;
    var peak = 0;
    const size = 4 * AudioRangeReader.chunkSize;
    final reader = AudioRangeReader(
      clientFactory:
          () => MockClient((request) async {
            final match =
                RegExp(
                  r'bytes=(\d+)-(\d+)',
                ).firstMatch(request.headers['range']!)!;
            final start = int.parse(match[1]!);
            final end = int.parse(match[2]!);
            active++;
            if (active > peak) peak = active;
            await Future<void>.delayed(
              Duration(milliseconds: start == 0 ? 30 : 1),
            );
            active--;
            return http.Response.bytes(
              List.filled(end - start + 1, start ~/ AudioRangeReader.chunkSize),
              206,
              headers: {'content-range': 'bytes $start-$end/$size'},
            );
          }),
    );
    final chunks =
        await reader
            .read(Uri.parse('https://example.com/audio'), size, parallelism: 3)
            .toList();
    expect(peak, 3);
    expect(chunks.map((chunk) => chunk.first), [0, 1, 2, 3]);
    expect(chunks.fold<int>(0, (n, chunk) => n + chunk.length), size);
    await expectLater(
      reader
          .read(Uri.parse('https://example.com/audio'), size, parallelism: 4)
          .drain<void>(),
      throwsArgumentError,
    );
  });
  test('ranges are bounded, contiguous and respect a seek offset', () async {
    final requested = <String>[];
    final reader = AudioRangeReader(
      clientFactory:
          () => MockClient((request) async {
            final range = request.headers['range']!;
            requested.add(range);
            final match = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(range)!;
            final start = int.parse(match[1]!);
            final end = int.parse(match[2]!);
            return http.Response.bytes(
              List.filled(end - start + 1, 42),
              206,
              headers: {'content-range': 'bytes $start-$end/600000'},
            );
          }),
    );
    final bytes =
        await reader
            .read(
              Uri.parse('https://example.com/audio'),
              600000,
              start: 1234,
              end: 540000,
            )
            .expand((x) => x)
            .length;
    expect(bytes, 540000 - 1234);
    expect(requested, [
      'bytes=1234-263377',
      'bytes=263378-525521',
      'bytes=525522-539999',
    ]);
  });
  test('denied, truncated and wrong ranges are rejected', () async {
    for (final response in [
      http.Response('', 403),
      http.Response.bytes(
        [1, 2],
        206,
        headers: {'content-range': 'bytes 0-999/1000'},
      ),
      http.Response.bytes(
        List.filled(1000, 1),
        206,
        headers: {'content-range': 'bytes 1-1000/1001'},
      ),
    ]) {
      final reader = AudioRangeReader(
        clientFactory: () => MockClient((_) async => response),
      );
      await expectLater(
        reader.read(Uri.parse('https://example.com/audio'), 1000).drain<void>(),
        response.statusCode == 403
            ? throwsA(isA<AudioRangeException>())
            : throwsFormatException,
      );
    }
  });
}

class _StreamingClient extends http.BaseClient {
  _StreamingClient(this.body);
  final Stream<List<int>> body;
  bool closed = false;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(
        body,
        206,
        headers: {'content-range': 'bytes 0-9/10'},
      );
  @override
  void close() {
    closed = true;
  }
}
