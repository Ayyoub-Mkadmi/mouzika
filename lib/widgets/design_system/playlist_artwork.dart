import 'dart:io';
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import '../../models/playlist.dart';
import '../../models/track.dart';
import '../../models/track_id.dart';
import 'track_artwork.dart';

class PlaylistArtwork extends StatelessWidget {
  const PlaylistArtwork({
    super.key,
    required this.playlist,
    required this.size,
  });
  final Playlist playlist;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (Hive.isBoxOpen('tracks')) {
      final box = Hive.box<Track>('tracks');
      for (final ref in [
        if (playlist.artworkRef != null) playlist.artworkRef!,
        ...playlist.songs,
      ]) {
        for (final track in box.values) {
          if (track.mp3Path != ref &&
              TrackId.youtube(track.videoId).value != ref)
            continue;
          if (track.thumbPath.isNotEmpty &&
              File(track.thumbPath).existsSync()) {
            return TrackArtwork(localPath: track.thumbPath, size: size);
          }
          if (track.videoId.isNotEmpty) {
            return TrackArtwork(
              networkUrl:
                  'https://i.ytimg.com/vi/${track.videoId}/mqdefault.jpg',
              size: size,
              useCachedNetworkImage: true,
            );
          }
        }
      }
    }
    return TrackArtwork(size: size);
  }
}
