import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mouzika/services/audio_player_manager.dart';
import 'package:mouzika/services/auto_play_service.dart';
import 'package:mouzika/services/stream_loading_state.dart';
import 'package:audio_service/audio_service.dart';
import 'package:cached_network_image/cached_network_image.dart';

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
    final primaryColor = Theme.of(context).primaryColor;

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

  /// Loading state mini player — shows while stream is being downloaded
  Widget _buildLoadingMiniPlayer(bool isDark, Color primaryColor) {
    final video = _loadingState.video!;

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        height: 65,
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6.0),
        decoration: _miniPlayerDecoration(isDark),
        child: ValueListenableBuilder<double>(
          valueListenable: _loadingState.progress,
          builder:
              (_, pct, __) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        // Thumbnail with progress ring
                        SizedBox(
                          width: 45,
                          height: 45,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox(
                                width: 45,
                                height: 45,
                                child: CircularProgressIndicator(
                                  value: pct > 0.05 ? pct : null,
                                  strokeWidth: 2,
                                  color: primaryColor,
                                  backgroundColor:
                                      isDark
                                          ? Colors.grey[700]
                                          : Colors.grey[300],
                                ),
                              ),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: SizedBox(
                                  width: 35,
                                  height: 35,
                                  child: Image.network(
                                    video.thumbnailUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder:
                                        (_, __, ___) =>
                                            _buildFallbackArt(primaryColor),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Title + progress info
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                video.title,
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                pct < 0.08
                                    ? 'Connecting...'
                                    : pct < 0.95
                                    ? 'Downloading ${(pct * 100).toInt()}%'
                                    : 'Starting playback...',
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  color: primaryColor,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                              ),
                            ],
                          ),
                        ),
                        // Pulsing loading indicator
                        SizedBox(
                          width: 32,
                          height: 32,
                          child: CircularProgressIndicator(
                            value: pct > 0.05 ? pct : null,
                            strokeWidth: 2.5,
                            color: primaryColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Bottom progress bar
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: pct > 0.05 ? pct : null,
                      minHeight: 2,
                      backgroundColor:
                          isDark ? Colors.grey[800] : Colors.grey[200],
                      valueColor: AlwaysStoppedAnimation(primaryColor),
                    ),
                  ),
                ],
              ),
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

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        height: 65,
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6.0),
        decoration: _miniPlayerDecoration(isDark),
        child: Row(
          children: [
            // Thumbnail
            ClipRRect(
              borderRadius: BorderRadius.circular(6.0),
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
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white : Colors.black87,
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
                                        style: GoogleFonts.poppins(
                                          fontSize: 10,
                                          color:
                                              isDark
                                                  ? Colors.grey[500]
                                                  : Colors.grey[500],
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                )
                                : const SizedBox.shrink(key: ValueKey('empty')),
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
                  iconSize: 32,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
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
                      _audioPlayer.pause();
                    } else {
                      _audioPlayer.play();
                    }
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  BoxDecoration _miniPlayerDecoration(bool isDark) {
    return BoxDecoration(
      color: isDark ? Colors.grey[850] : Colors.white,
      border: Border(
        top: BorderSide(
          color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
          width: 0.5,
        ),
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.1),
          blurRadius: 5,
          offset: const Offset(0, -2),
        ),
      ],
    );
  }

  Widget _buildFallbackArt(Color color) {
    return Container(
      width: 45,
      height: 45,
      color: color.withOpacity(0.3),
      child: Icon(Icons.music_note, color: color, size: 24),
    );
  }
}
