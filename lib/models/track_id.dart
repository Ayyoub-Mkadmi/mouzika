import 'dart:io';
import 'dart:math';
import 'package:hive/hive.dart';
import 'track.dart';

/// A logical track identifier. Audio paths are locations, never identities.
class TrackId {
  const TrackId._(this.value);
  final String value;

  static TrackId youtube(String videoId) => TrackId._('youtube:$videoId');
  static TrackId local(String durableId) => TrackId._('local:$durableId');
  static TrackId newLocal() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return local(
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(),
    );
  }

  static TrackId? parse(String value) {
    if (value.startsWith('youtube:') && value.length == 19) {
      return TrackId._(value);
    }
    if (value.startsWith('local:') && value.length > 6) {
      return TrackId._(value);
    }
    return null;
  }

  static TrackId? fromLegacy(String reference, Iterable<Track> tracks) {
    final parsed = parse(reference);
    if (parsed != null) return parsed;
    if (RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(reference)) {
      return youtube(reference);
    }
    for (final track in tracks) {
      if (track.mp3Path == reference && track.videoId.isNotEmpty) {
        return youtube(track.videoId);
      }
    }
    return null;
  }

  /// Resolve a downloaded location at use time, so moved/missing files are visible.
  File? downloadedFile() {
    if (!value.startsWith('youtube:') || !Hive.isBoxOpen('tracks')) return null;
    final id = value.substring(8);
    final box = Hive.box<Track>('tracks');
    final track =
        box.get(id) ??
        box.values.cast<Track?>().firstWhere(
          (candidate) => candidate?.videoId == id,
          orElse: () => null,
        );
    if (track == null || track.mp3Path.isEmpty) return null;
    return File(track.mp3Path);
  }

  static String? localPath(String reference) {
    final id = parse(reference);
    if (id == null) return reference;
    return id.downloadedFile()?.path;
  }

  static Track? downloadedTrack(String reference) {
    if (!Hive.isBoxOpen('tracks')) return null;
    final id = parse(reference);
    final box = Hive.box<Track>('tracks');
    for (final track in box.values) {
      if (id != null && id.value == youtube(track.videoId).value) return track;
      if (track.mp3Path == reference) return track;
    }
    return null;
  }

  @override
  String toString() => value;

  @override
  bool operator ==(Object other) => other is TrackId && value == other.value;

  @override
  int get hashCode => value.hashCode;
}
