import 'dart:async';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class CacheCapacityException implements Exception {
  const CacheCapacityException();
  @override
  String toString() => 'Audio cache is full';
}

/// One accounting and reservation owner for all evictable audio directories.
class AudioStorageManager {
  AudioStorageManager(this.directories, {this.maxBytes = 500 * 1024 * 1024});
  final List<Directory> directories;
  final int maxBytes;
  static AudioStorageManager? _instance;

  static Future<AudioStorageManager> get instance async {
    final existing = _instance;
    if (existing != null) return existing;
    final temp = await getTemporaryDirectory();
    final support = await getApplicationSupportDirectory();
    return _instance ??= AudioStorageManager([
      Directory('${temp.path}/mouzika_audio_v3'),
      Directory('${support.path}/listening_history_audio_v1'),
    ]);
  }

  Future<void> _tail = Future.value();
  final Map<int, _ReservationState> _reservations = {};
  final Set<String> _protectedIds = {};
  int _sequence = 0;

  void setProtectedIds(Set<String> ids) {
    _protectedIds
      ..clear()
      ..addAll(ids);
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<AudioReservation> reserve(String id, int expectedBytes) =>
      _serial(() async {
        if (expectedBytes <= 0 || expectedBytes > maxBytes) {
          throw const CacheCapacityException();
        }
        await _makeRoom(expectedBytes, excludingId: id);
        final token = ++_sequence;
        _reservations[token] = _ReservationState(id, expectedBytes);
        return AudioReservation._(this, token);
      });

  Future<void> reconcile({bool startup = false}) => _serial(() async {
    if (startup) {
      for (final directory in directories) {
        if (!await directory.exists()) continue;
        await for (final entity in directory.list(followLinks: false)) {
          if (entity is File && entity.path.endsWith('.part')) {
            final id = entity.uri.pathSegments.last.split('.').first;
            if (!_protectedIds.contains(id) &&
                !_reservations.values.any(
                  (reservation) => reservation.id == id,
                )) {
              await entity.delete();
            }
          }
        }
      }
    }
    await _makeRoom(0);
  });

  Future<void> _makeRoom(int requested, {String? excludingId}) async {
    final files = <File>[];
    for (final directory in directories) {
      if (!await directory.exists()) continue;
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is File &&
            (entity.path.endsWith('.m4a') || entity.path.endsWith('.mp3'))) {
          files.add(entity);
        }
      }
    }
    var used = 0;
    for (final file in files) {
      try {
        used += await file.length();
      } catch (_) {}
    }
    used += _reservations.values.fold<int>(0, (sum, item) => sum + item.bytes);
    if (used + requested <= maxBytes) return;
    final dated = <(File, DateTime)>[];
    for (final file in files) {
      try {
        dated.add((file, await file.lastModified()));
      } catch (_) {}
    }
    dated.sort((a, b) => a.$2.compareTo(b.$2));
    for (final (file, _) in dated) {
      final id = file.uri.pathSegments.last.split('.').first;
      if (id == excludingId ||
          _protectedIds.contains(id) ||
          _reservations.values.any((reservation) => reservation.id == id)) {
        continue;
      }
      try {
        final length = await file.length();
        await file.delete();
        used -= length;
      } catch (_) {}
      if (used + requested <= maxBytes) return;
    }
    throw const CacheCapacityException();
  }

  Future<void> _adjust(int token, int actualBytes) => _serial(() async {
    final state = _reservations[token];
    if (state == null) throw StateError('Reservation has ended');
    if (actualBytes <= 0 || actualBytes > maxBytes) {
      throw const CacheCapacityException();
    }
    if (actualBytes > state.bytes) {
      final extra = actualBytes - state.bytes;
      await _makeRoom(extra, excludingId: state.id);
    }
    state.bytes = actualBytes;
  });

  Future<void> _commit(int token, File completed) => _serial(() async {
    final state = _reservations[token];
    if (state == null) throw StateError('Reservation has ended');
    final completedPath = completed.absolute.path.replaceAll('\\', '/');
    if (!directories.any(
      (dir) => completedPath.startsWith(
        '${dir.absolute.path.replaceAll('\\', '/')}/',
      ),
    )) {
      throw ArgumentError('Completed audio is outside managed storage');
    }
    if (!await completed.exists() || await completed.length() > state.bytes) {
      throw StateError('Completed audio exceeds reservation');
    }
    _reservations.remove(token);
  });

  Future<void> _release(int token) => _serial(() async {
    _reservations.remove(token);
  });

  Future<int> usedBytes() => _serial(() async {
    var total = _reservations.values.fold<int>(
      0,
      (sum, item) => sum + item.bytes,
    );
    for (final directory in directories) {
      if (!await directory.exists()) continue;
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is File &&
            (entity.path.endsWith('.m4a') || entity.path.endsWith('.mp3'))) {
          total += await entity.length();
        }
      }
    }
    return total;
  });
}

class _ReservationState {
  _ReservationState(this.id, this.bytes);
  final String id;
  int bytes;
}

class AudioReservation {
  AudioReservation._(this._manager, this._token);
  final AudioStorageManager _manager;
  final int _token;
  Future<void> adjust(int bytes) => _manager._adjust(_token, bytes);
  Future<void> commit(File file) => _manager._commit(_token, file);
  Future<void> release() => _manager._release(_token);
}
