import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import '../models/track_id.dart';

/// Owns playlist persistence and the reversible legacy-reference migration.
class PlaylistRepository {
  PlaylistRepository._();
  static final instance = PlaylistRepository._();
  static const _key = 'playlists_v2';
  static const _legacyKey = 'playlists';
  static const _backupKey = 'playlists_v2_previous';
  final ValueNotifier<int> revision = ValueNotifier(0);
  Future<void> _tail = Future.value();

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<List<Playlist>> load() => _serial(() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_key);
    if (stored != null) {
      try {
        final playlists = _decode(stored);
        if ((jsonDecode(stored) as List).any((item) => item['id'] == null)) {
          await _write(prefs, playlists);
        }
        return playlists;
      } on FormatException {
        if (!await prefs.setString('playlists_v2_corrupt_backup', stored)) {
          rethrow;
        }
        final backup = prefs.getString(_backupKey);
        if (backup != null) {
          try {
            final recovered = _decode(backup);
            if (!await prefs.setString(_key, backup)) {
              throw StateError('Could not restore playlist backup');
            }
            revision.value++;
            return recovered;
          } on FormatException {
            // Fall through to the untouched legacy snapshot.
          }
        }
        await prefs.remove(_key);
      }
    }
    final legacy = prefs.getStringList(_legacyKey) ?? const [];
    final tracks =
        Hive.isBoxOpen('tracks')
            ? Hive.box<Track>('tracks').values.toList()
            : <Track>[];
    final migrated = <Playlist>[];
    for (final raw in legacy) {
      try {
        final playlist = Playlist.fromJson(jsonDecode(raw));
        migrated.add(
          Playlist(
            id: playlist.id,
            name: playlist.name,
            description: playlist.description,
            artworkRef: playlist.artworkRef,
            version: playlist.version,
            songs: [
              for (final ref in playlist.songs)
                TrackId.fromLegacy(ref, tracks)?.value ?? ref,
            ],
          ),
        );
      } catch (error) {
        debugPrint('Skipping malformed legacy playlist: $error');
      }
    }
    // Leave the original key untouched so migration can be retried or rolled back.
    if (migrated.isNotEmpty) await _write(prefs, migrated);
    return migrated;
  });

  List<Playlist> _decode(String raw) {
    try {
      return (jsonDecode(raw) as List)
          .map((item) => Playlist.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (error) {
      debugPrint('Playlist snapshot unreadable: $error');
      throw FormatException('Playlist snapshot unreadable', raw);
    }
  }

  Future<Playlist> put(Playlist playlist) => _serial(() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_key);
    final playlists = stored == null ? <Playlist>[] : _decode(stored);
    final index = playlists.indexWhere((item) => item.id == playlist.id);
    if (index < 0) {
      if (playlist.version != 0) throw PlaylistConflictException(playlist.id);
      playlists.add(playlist.copyWith(version: 1));
    } else {
      if (playlist.version != playlists[index].version) {
        throw PlaylistConflictException(playlist.id);
      }
      playlists[index] = playlist.copyWith(version: playlist.version + 1);
    }
    await _write(prefs, playlists);
    return playlists[index < 0 ? playlists.length - 1 : index];
  });

  Future<void> remove(String playlistId, {int? expectedVersion}) =>
      _serial(() async {
        final prefs = await SharedPreferences.getInstance();
        final stored = prefs.getString(_key);
        if (stored == null) return;
        final playlists = _decode(stored);
        final existing = playlists.where((item) => item.id == playlistId);
        if (existing.isEmpty) return;
        if (expectedVersion != null &&
            existing.first.version != expectedVersion) {
          throw PlaylistConflictException(playlistId);
        }
        playlists.removeWhere((item) => item.id == playlistId);
        await _write(prefs, playlists);
      });

  Future<void> _write(SharedPreferences prefs, List<Playlist> playlists) async {
    final snapshot = jsonEncode(playlists.map((p) => p.toJson()).toList());
    final previous = prefs.getString(_key);
    if (previous != null && !await prefs.setString(_backupKey, previous)) {
      throw StateError('Could not back up playlists');
    }
    if (!await prefs.setString(_key, snapshot)) {
      throw StateError('Playlist write failed');
    }
    revision.value++;
  }

  Future<void> removeDownloadedLocation(String path, String? videoId) =>
      _serial(() async {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(_key);
        if (raw == null) return;
        final playlists = _decode(raw);
        final id = videoId == null ? null : TrackId.youtube(videoId).value;
        var changed = false;
        for (var index = 0; index < playlists.length; index++) {
          final playlist = playlists[index];
          final before = playlist.songs.length;
          // Once the only metadata record is removed, a canonical remote
          // reference would no longer have a usable title or playback route.
          playlist.songs.removeWhere((ref) => ref == path || ref == id);
          if (playlist.songs.length != before) {
            playlists[index] = playlist.copyWith(version: playlist.version + 1);
            changed = true;
          }
        }
        if (changed) await _write(prefs, playlists);
      });
}

class PlaylistConflictException implements Exception {
  const PlaylistConflictException(this.playlistId);
  final String playlistId;
  @override
  String toString() => 'Playlist changed in another screen';
}
