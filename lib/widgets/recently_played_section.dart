import '../services/playback_actions.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:mouzika/models/track.dart';
import 'design_system/mouzika_section_heading.dart';
import 'design_system/track_artwork.dart';

class RecentlyPlayedSection extends StatelessWidget {
  final List<Track> tracks;
  final Function() onRefreshTracks;

  const RecentlyPlayedSection({
    super.key,
    required this.tracks,
    required this.onRefreshTracks,
  });

  Widget _buildSectionTitle(BuildContext context) {
    return const MouzikaSectionHeading(title: 'Recently played');
  }

  Widget _buildThumbnailWidget(Track track, BuildContext context) {
    if (track.thumbPath.isNotEmpty) {
      final thumbFile = File(track.thumbPath);
      if (thumbFile.existsSync()) {
        return Hero(
          tag: 'track_${track.videoId}',
          child: TrackArtwork(localPath: track.thumbPath, size: 120),
        );
      }
    }

    return const TrackArtwork(size: 120);
  }

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) return const SizedBox.shrink();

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
              itemCount: tracks.length,
              physics: const BouncingScrollPhysics(),
              itemBuilder: (context, index) {
                final track = tracks[index];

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
                            final playlist =
                                tracks
                                    .where((t) => File(t.mp3Path).existsSync())
                                    .map((t) => File(t.mp3Path))
                                    .toList();
                            await playLocalTracks(
                              context,
                              playlist,
                              initialIndex: playlist.indexWhere(
                                (file) => file.path == track.mp3Path,
                              ),
                            );
                            onRefreshTracks();
                          },
                          borderRadius: BorderRadius.circular(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildThumbnailWidget(track, context),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: 120,
                                child: Text(
                                  track.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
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
