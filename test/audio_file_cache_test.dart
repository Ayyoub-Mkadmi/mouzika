import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mouzika/services/audio_file_cache.dart';

class StreamClient extends http.BaseClient {
  StreamClient(this.respond);
  final Future<http.StreamedResponse> Function() respond;
  bool closed = false;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => respond();
  @override
  void close() {
    closed = true;
  }
}

void main() {
  late Directory directory;
  final url = Uri.parse('https://audio.example/track');
  final audio = [0x49, 0x44, 0x33, ...List.filled(12000, 0)];
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('mouzika-cache-test-');
  });
  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test(
    'interrupted downloads are removed and a subsequent attempt can succeed',
    () async {
      var calls = 0;
      final clients = <StreamClient>[];
      final cache = AudioFileCache(
        directory,
        clientFactory: () {
          final client = StreamClient(() async {
            calls++;
            if (calls == 1) {
              Stream<List<int>> broken() async* {
                yield audio;
                throw const SocketException('connection lost');
              }

              return http.StreamedResponse(broken(), 200);
            }
            return http.StreamedResponse(
              Stream.value(audio),
              200,
              contentLength: audio.length,
            );
          });
          clients.add(client);
          return client;
        },
      );
      await expectLater(
        cache.resolve('track', url),
        throwsA(isA<SocketException>()),
      );
      expect(await directory.list().toList(), isEmpty);
      final file = await cache.resolve('track', url);
      expect(await file.readAsBytes(), audio);
      expect(clients.every((client) => client.closed), isTrue);
    },
  );

  test(
    'concurrent requests share one transfer and completed files are reused',
    () async {
      var calls = 0;
      final body = StreamController<List<int>>();
      final started = Completer<void>();
      final cache = AudioFileCache(
        directory,
        clientFactory:
            () => StreamClient(() async {
              calls++;
              started.complete();
              return http.StreamedResponse(
                body.stream,
                200,
                contentLength: audio.length,
              );
            }),
      );
      final first = cache.resolve('track', url);
      await started.future;
      final progress = <double>[];
      final second = cache.resolve('track', url, onProgress: progress.add);
      expect(await File('${directory.path}/track.mp3').exists(), isFalse);
      body.add(audio);
      await body.close();
      final file = await first;
      expect((await second).path, file.path);
      expect((await cache.resolve('track', url)).path, file.path);
      expect(calls, 1);
      expect(progress.any((value) => value > 0 && value < 1), isTrue);
      expect(progress.last, 1);
    },
  );

  test('short transfer, HTML, and invalid audio are never published', () async {
    for (final response in [
      http.StreamedResponse(
        Stream.value(audio),
        200,
        contentLength: audio.length + 10,
      ),
      http.StreamedResponse(
        Stream.value(audio),
        200,
        headers: {'content-type': 'text/html'},
      ),
      http.StreamedResponse(Stream.value(List.filled(12000, 65)), 200),
    ]) {
      final cache = AudioFileCache(
        directory,
        clientFactory: () => StreamClient(() async => response),
      );
      await expectLater(cache.resolve('track', url), throwsFormatException);
      expect(await directory.list().toList(), isEmpty);
    }
  });

  test('an invalid cached file is replaced rather than replayed', () async {
    await File(
      '${directory.path}/track.mp3',
    ).writeAsBytes(List.filled(20000, 65));
    final cache = AudioFileCache(
      directory,
      clientFactory:
          () => StreamClient(
            () async => http.StreamedResponse(Stream.value(audio), 200),
          ),
    );
    expect(await (await cache.resolve('track', url)).readAsBytes(), audio);
  });

  test('M4A is published with its real extension and reused', () async {
    final m4a = [
      0,
      0,
      0,
      32,
      0x66,
      0x74,
      0x79,
      0x70,
      0x4d,
      0x34,
      0x41,
      0x20,
      ...List.filled(2000, 0),
    ];
    var requests = 0;
    final cache = AudioFileCache(
      directory,
      clientFactory:
          () => StreamClient(() async {
            requests++;
            return http.StreamedResponse(
              Stream.value(m4a),
              200,
              headers: {'content-type': 'audio/mp4'},
              contentLength: m4a.length,
            );
          }),
    );
    final file = await cache.resolve('aac', url, extension: 'm4a');
    expect(file.path, endsWith('.m4a'));
    expect(await AudioFileCache.isValidAudio(file), isTrue);
    expect((await cache.resolve('aac', url, extension: 'm4a')).path, file.path);
    expect(requests, 1);
    await expectLater(
      cache.resolve('aac', url, extension: '../other'),
      throwsArgumentError,
    );
  });
}
