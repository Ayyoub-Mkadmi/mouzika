import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mouzika/services/audio_file_cache.dart';
import 'package:mouzika/services/audio_storage_manager.dart';

void main() {
  late Directory root;
  late Directory cache;
  late Directory history;
  late AudioStorageManager storage;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('mouzika-budget-');
    cache = Directory('${root.path}/cache')..createSync();
    history = Directory('${root.path}/history')..createSync();
    storage = AudioStorageManager([cache, history], maxBytes: 12);
  });
  tearDown(() async => root.delete(recursive: true));

  test('concurrent reservations cannot overcommit capacity', () async {
    final first = await storage.reserve('a', 8);
    await expectLater(
      storage.reserve('b', 8),
      throwsA(isA<CacheCapacityException>()),
    );
    expect(await storage.usedBytes(), 8);
    await first.release();
    final second = await storage.reserve('b', 8);
    await second.release();
  });

  test('actual size above estimate must fit before publication', () async {
    final first = await storage.reserve('a', 5);
    final second = await storage.reserve('b', 6);
    await expectLater(first.adjust(8), throwsA(isA<CacheCapacityException>()));
    expect(await storage.usedBytes(), 11);
    await second.release();
    await first.adjust(8);
    final file = File('${cache.path}/a.m4a');
    await file.writeAsBytes(List.filled(8, 1));
    await first.commit(file);
    expect(await storage.usedBytes(), 8);
  });

  test('active audio is protected and older audio is evicted later', () async {
    final file = File('${history.path}/playing.m4a');
    await file.writeAsBytes(List.filled(7, 1));
    storage.setProtectedIds({'playing'});
    await expectLater(
      storage.reserve('new', 7),
      throwsA(isA<CacheCapacityException>()),
    );
    expect(await file.exists(), true);
    storage.setProtectedIds({});
    final reservation = await storage.reserve('new', 7);
    expect(await file.exists(), false);
    await reservation.release();
  });

  test(
    'startup removes partials, keeps explicit downloads outside managed dirs',
    () async {
      final partial = File('${cache.path}/broken.m4a.part');
      final download = File('${root.path}/user_download.m4a');
      await partial.writeAsBytes([1]);
      await download.writeAsBytes(List.filled(20, 1));
      await storage.reconcile(startup: true);
      expect(await partial.exists(), false);
      expect(await download.exists(), true);
      expect(await storage.usedBytes(), 0);
    },
  );

  test('failed transfer releases capacity and removes partial audio', () async {
    final cacheWriter = AudioFileCache(cache);
    final reservation = await storage.reserve('broken', 10);
    Stream<List<int>> broken() async* {
      yield [0x49, 0x44, 0x33, ...List.filled(4, 0)];
      throw const SocketException('cancelled');
    }

    try {
      await expectLater(
        cacheWriter.resolve(
          'broken',
          Uri.parse('https://example.invalid/audio'),
          audioStream: broken(),
          expectedLength: 10,
          reservation: reservation,
        ),
        throwsA(isA<SocketException>()),
      );
    } finally {
      await reservation.release();
    }
    expect(await cache.list().toList(), isEmpty);
    expect(await storage.usedBytes(), 0);
    final retry = await storage.reserve('retry', 10);
    await retry.release();
  });

  test('declared size overrun is rejected before cache publication', () async {
    final reservation = await storage.reserve('oversize', 5);
    try {
      await expectLater(
        AudioFileCache(cache).resolve(
          'oversize',
          Uri.parse('https://example.invalid/audio'),
          audioStream: Stream.value([0x49, 0x44, 0x33, ...List.filled(8, 0)]),
          expectedLength: 5,
          reservation: reservation,
        ),
        throwsFormatException,
      );
    } finally {
      await reservation.release();
    }
    expect(await storage.usedBytes(), 0);
    expect(await cache.list().toList(), isEmpty);
  });
}
