import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mouzika/services/audio_player_manager.dart';
import 'package:mouzika/services/auto_play_service.dart';
import 'package:mouzika/services/playback_coordinator.dart';
import 'package:mouzika/services/stream_loading_state.dart';
import 'package:audio_service/audio_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../theme/mouzika_tokens.dart';

class MiniPlayerWidget extends StatefulWidget {
  final VoidCallback? onTap;

  const MiniPlayerWidget({super.key, this.onTap});

  @override
  State<MiniPlayerWidget> createState() => _MiniPlayerWidgetState();
}

class _MiniPlayerWidgetState extends State<MiniPlayerWidget> {
  final AudioPlayer _audioPlayer = AudioPlayerManager().audioPlayer;
  final StreamLoadingState _loadingState = StreamLoadingState();

  Stream<MediaItem?> get _mediaItemStream =>
      _audioPlayer.sequenceStateStream
          .map((state) => state.currentSource?.tag as MediaItem?)
          .distinct();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;

    // Listen to loading state — show loading mini player even before audio starts
    return ListenableBuilder(
      listenable: _loadingState,
      builder: (context, _) {
        final isStreamLoading = _loadingState.isLoading.value;
        if (isStreamLoading && _loadingState.video != null) {
          return _buildLoadingMiniPlayer(isDark, primaryColor);
        }

        // Normal mini player when audio is playing
        return StreamBuilder<MediaItem?>(
          stream: _mediaItemStream,
          builder: (context, mediaItemSnapshot) {
            final mediaItem = mediaItemSnapshot.data;
            if (mediaItem == null) return const SizedBox.shrink();
            return _buildNormalMiniPlayer(mediaItem, isDark, primaryColor);
          },
        );
      },
    );
  }

  /// Calm preparing state using the same card treatment as the player.
  Widget _buildLoadingMiniPlayer(bool isDark, Color primaryColor) {
    final video = _loadingState.video!;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Preparing ${video.title}',
      child: Container(
        height: 65,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: _miniPlayerDecoration(),
        child: Row(
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: Image.network(
                video.thumbnailUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _buildFallbackArt(primaryColor),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    video.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  Text(
                    'Getting your music ready',
                    maxLines: 1,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.graphic_eq_rounded, color: primaryColor, size: 23),
          ],
        ),
      ),
    );
  }

  /// Normal mini player — song is playing
  Widget _buildNormalMiniPlayer(
    MediaItem mediaItem,
    bool isDark,
    Color primaryColor,
  ) {
    bool isLocalArt = mediaItem.artUri?.scheme == 'file';
    File? localArtFile;
    if (isLocalArt && mediaItem.artUri != null) {
      try {
        localArtFile = File.fromUri(mediaItem.artUri!);
        isLocalArt = localArtFile.existsSync();
      } catch (_) {
        isLocalArt = false;
      }
    }

    return Semantics(
      button: true,
      label: 'Now playing ${mediaItem.title}',
      child: InkWell(
        onTap: widget.onTap,
        child: Container(
          height: 65,
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6.0),
          decoration: _miniPlayerDecoration(),
          child: Row(
            children: [
              // Thumbnail
              ClipRRect(
                borderRadius: BorderRadius.zero,
                child: SizedBox(
                  width: 45,
                  height: 45,
                  child:
                      isLocalArt && localArtFile != null
                          ? Image.file(
                            localArtFile,
                            key: ValueKey(mediaItem.artUri.toString()),
                            fit: BoxFit.cover,
                            errorBuilder:
                                (_, __, ___) => _buildFallbackArt(primaryColor),
                          )
                          : mediaItem.artUri != null
                          ? CachedNetworkImage(
                            imageUrl: mediaItem.artUri.toString(),
                            key: ValueKey(mediaItem.artUri.toString()),
                            fit: BoxFit.cover,
                            placeholder:
                                (_, __) => _buildFallbackArt(
                                  primaryColor.withOpacity(0.5),
                                ),
                            errorWidget:
                                (_, __, ___) => _buildFallbackArt(primaryColor),
                          )
                          : _buildFallbackArt(primaryColor),
                ),
              ),
              const SizedBox(width: 12),
              // Title + Up Next
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      mediaItem.title,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    // Up Next indicator
                    ValueListenableBuilder<String?>(
                      valueListenable: AutoPlayService().upNextTitle,
                      builder: (_, upNext, __) {
                        return AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          child:
                              upNext != null
                                  ? Row(
                                    key: ValueKey(upNext),
                                    children: [
                                      Icon(
                                        Icons.skip_next_rounded,
                                        size: 12,
                                        color:
                                            isDark
                                                ? Colors.grey[500]
                                                : Colors.grey[500],
                                      ),
                                      const SizedBox(width: 3),
                                      Expanded(
                                        child: Text(
                                          'Up next: $upNext',
                                          style:
                                              Theme.of(
                                                context,
                                              ).textTheme.labelSmall,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  )
                                  : const SizedBox.shrink(
                                    key: ValueKey('empty'),
                                  ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Play/Pause Button
              StreamBuilder<PlayerState>(
                stream: _audioPlayer.playerStateStream,
                builder: (context, playerStateSnapshot) {
                  final playerState = playerStateSnapshot.data;
                  final processingState =
                      playerState?.processingState ?? ProcessingState.idle;
                  final playing = playerState?.playing ?? false;
                  final isBuffering =
                      processingState == ProcessingState.buffering ||
                      processingState == ProcessingState.loading;

                  if (processingState == ProcessingState.idle) {
                    return const SizedBox(width: 40);
                  }

                  return IconButton(
                    tooltip: playing ? 'Pause' : 'Play',
                    iconSize: 32,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: MouzikaTokens.controlTarget,
                      minHeight: MouzikaTokens.controlTarget,
                    ),
                    icon:
                        isBuffering
                            ? SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: primaryColor,
                              ),
                            )
                            : Icon(
                              playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: primaryColor,
                            ),
                    onPressed: () {
                      if (playing) {
                        PlaybackCoordinator().pause();
                      } else {
                        PlaybackCoordinator().play();
                      }
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  BoxDecoration _miniPlayerDecoration() {
    final colorScheme = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: colorScheme.surface,
      border: Border(
        top: BorderSide(
          color: colorScheme.onSurface,
          width: MouzikaTokens.border,
        ),
      ),
      boxShadow: [
        BoxShadow(
          color: colorScheme.onSurface,
          offset: const Offset(0, -MouzikaTokens.shadowOffset),
        ),
      ],
    );
  }

  Widget _buildFallbackArt(Color color) {
    return Container(
      width: 45,
      height: 45,
      color: Theme.of(context).colorScheme.secondary,
      child: Icon(Icons.music_note, color: color, size: 24),
    );
  }
}
