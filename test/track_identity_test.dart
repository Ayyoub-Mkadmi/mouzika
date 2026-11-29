import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mouzika/models/track.dart';
import 'package:mouzika/models/track_id.dart';

void main() {
  test('remote, downloaded, and legacy path resolve to one identity', () {
    final track = Track(
      videoId: 'abcdefghijk',
      title: 'Song',
      mp3Path: '/music/song.m4a',
      thumbPath: '',
      duration: '',
    );
    final fromPath = TrackId.fromLegacy(track.mp3Path, [track]);
    final fromVideo = TrackId.fromLegacy(track.videoId, [track]);
    expect(fromPath, TrackId.youtube(track.videoId));
    expect(fromVideo, fromPath);
    expect(TrackId.fromLegacy('/missing/file.m4a', [track]), isNull);
  });

  test('local-only IDs are durable values and unique', () {
    final first = TrackId.newLocal();
    final second = TrackId.newLocal();
    expect(first, isNot(second));
    expect(TrackId.parse(first.value), first);
  });

  test('download location resolves at use time', () async {
    final temp = await Directory.systemTemp.createTemp('mouzika-identity-');
    Hive.init(temp.path);
    Hive.registerAdapter(TrackAdapter());
    final box = await Hive.openBox<Track>('tracks');
    final file = File('${temp.path}/song.m4a');
    await box.put(
      'abcdefghijk',
      Track(
        videoId: 'abcdefghijk',
        title: 'Song',
        mp3Path: file.path,
        thumbPath: '',
        duration: '',
      ),
    );
    expect(TrackId.localPath('youtube:abcdefghijk'), file.path);
    await box.close();
    await temp.delete(recursive: true);
  });
}
