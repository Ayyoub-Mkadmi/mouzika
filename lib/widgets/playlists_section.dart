import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:mouzika/models/playlist.dart';
import 'package:mouzika/models/track.dart';
import 'package:mouzika/models/track_id.dart';
import 'package:mouzika/screens/playlist_details_screen.dart';
import 'package:mouzika/services/playlist_repository.dart';
import 'design_system/mouzika_section_heading.dart';
import 'design_system/track_artwork.dart';
import 'design_system/playlist_artwork.dart';

class PlaylistsSection extends StatelessWidget {
  final List<Playlist> playlists;
  final List<Track> tracks;
  final Function() onRefreshPlaylists;

  const PlaylistsSection({
    super.key,
    required this.playlists,
    required this.tracks,
    required this.onRefreshPlaylists,
  });

  Widget _buildSectionTitle(BuildContext context) {
    return const MouzikaSectionHeading(title: 'Your playlists');
  }

  Widget _buildPlaylistThumbnail(Playlist playlist, BuildContext context) {
    // Get first valid track in playlist for thumbnail
    if (playlist.songs.isNotEmpty) {
      for (final songPath in playlist.songs) {
        final track = tracks.firstWhere(
          (t) =>
              t.mp3Path == songPath ||
              TrackId.youtube(t.videoId).value == songPath,
          orElse:
              () => Track(
                videoId: '',
                title: '',
                mp3Path: '',
                thumbPath: '',
                duration: '',
              ),
        );

        if (track.thumbPath.isNotEmpty) {
          final thumbFile = File(track.thumbPath);
          if (thumbFile.existsSync()) {
            return TrackArtwork(localPath: track.thumbPath, size: 120);
          }
        }
      }
    }

    return PlaylistArtwork(playlist: playlist, size: 120);
  }

  @override
  Widget build(BuildContext context) {
    if (playlists.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(context),
        SizedBox(
          height: 200,
          child: AnimationLimiter(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: playlists.length,
              physics: const BouncingScrollPhysics(),
              itemBuilder: (context, index) {
                final playlist = playlists[index];

                return AnimationConfiguration.staggeredList(
                  position: index,
                  duration: const Duration(milliseconds: 375),
                  child: SlideAnimation(
                    horizontalOffset: 50.0,
                    child: FadeInAnimation(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 16),
                        child: InkWell(
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder:
                                    (context) => PlaylistDetailScreen(
                                      playlist: playlist,
                                      onPlaylistUpdated: (updated) async {
                                        final saved = await PlaylistRepository
                                            .instance
                                            .put(updated);
                                        onRefreshPlaylists();
                                        return saved;
                                      },
                                    ),
                              ),
                            );
                            onRefreshPlaylists();
                          },
                          borderRadius: BorderRadius.circular(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildPlaylistThumbnail(playlist, context),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: 120,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      playlist.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    Text(
                                      '${playlist.songs.length} song${playlist.songs.length != 1 ? 's' : ''}',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color:
                                                theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
