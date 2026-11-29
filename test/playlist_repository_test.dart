import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mouzika/models/playlist.dart';
import 'package:mouzika/models/track.dart';
import 'package:mouzika/services/playlist_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'migration preserves resolvable and missing legacy references',
    () async {
      final temp = await Directory.systemTemp.createTemp('mouzika-playlists-');
      Hive.init(temp.path);
      Hive.registerAdapter(TrackAdapter());
      final tracks = await Hive.openBox<Track>('tracks');
      await tracks.put(
        'abcdefghijk',
        Track(
          videoId: 'abcdefghijk',
          title: 'Song',
          mp3Path: '/music/song.m4a',
          thumbPath: '',
          duration: '',
        ),
      );
      final legacy = jsonEncode(
        Playlist(
          name: 'Old mix',
          songs: ['/music/song.m4a', '/missing/song.m4a'],
        ).toJson(),
      );
      SharedPreferences.setMockInitialValues({
        'playlists': [legacy],
      });

      final repository = PlaylistRepository.instance;
      final migrated = await repository.load();
      expect(migrated.single.songs, [
        'youtube:abcdefghijk',
        '/missing/song.m4a',
      ]);
      expect((await repository.load()).single.songs, migrated.single.songs);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('playlists'), [legacy]);

      await repository.removeDownloadedLocation(
        '/music/song.m4a',
        'abcdefghijk',
      );
      final afterDelete = await repository.load();
      expect(afterDelete.single.songs, ['/missing/song.m4a']);

      await tracks.close();
      await temp.delete(recursive: true);
    },
  );

  test('concurrent edits reject a stale playlist revision', () async {
    SharedPreferences.setMockInitialValues({});
    final repository = PlaylistRepository.instance;
    final created = await repository.put(Playlist(name: 'First', songs: []));
    final saved = await repository.put(created.copyWith(name: 'Second'));
    await expectLater(
      repository.put(created.copyWith(name: 'Stale')),
      throwsA(isA<PlaylistConflictException>()),
    );
    expect((await repository.load()).single.name, 'Second');
    expect(saved.version, created.version + 1);
  });

  test('different playlists serialize without losing either edit', () async {
    SharedPreferences.setMockInitialValues({});
    final repository = PlaylistRepository.instance;
    await Future.wait([
      repository.put(Playlist(name: 'First', songs: [])),
      repository.put(Playlist(name: 'Second', songs: [])),
    ]);
    expect((await repository.load()).map((p) => p.name).toSet(), {
      'First',
      'Second',
    });
  });

  test(
    'track deletion during edit rejects the stale screen snapshot',
    () async {
      SharedPreferences.setMockInitialValues({});
      final repository = PlaylistRepository.instance;
      final screenCopy = await repository.put(
        Playlist(name: 'Downloads', songs: ['youtube:abcdefghijk']),
      );
      await repository.removeDownloadedLocation(
        '/music/song.m4a',
        'abcdefghijk',
      );
      await expectLater(
        repository.put(screenCopy.copyWith(name: 'Edited title')),
        throwsA(isA<PlaylistConflictException>()),
      );
      final latest = (await repository.load()).single;
      expect(latest.songs, isEmpty);
      expect(latest.version, screenCopy.version + 1);
    },
  );

  test(
    'malformed current snapshot recovers its previous valid version',
    () async {
      final good = jsonEncode([
        Playlist(
          id: 'known',
          name: 'Recovered',
          songs: [],
          version: 2,
        ).toJson(),
      ]);
      SharedPreferences.setMockInitialValues({
        'playlists_v2': '{broken',
        'playlists_v2_previous': good,
      });
      final recovered = await PlaylistRepository.instance.load();
      expect(recovered.single.name, 'Recovered');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('playlists_v2_corrupt_backup'), '{broken');
    },
  );
}
