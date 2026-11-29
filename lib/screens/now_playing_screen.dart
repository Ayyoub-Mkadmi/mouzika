import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:just_audio/just_audio.dart';
import '../services/playback_coordinator.dart';
import 'package:mouzika/services/audio_player_manager.dart';
import 'package:rxdart/rxdart.dart';
import 'package:audio_service/audio_service.dart'; // Needed for MediaItem
import 'package:cached_network_image/cached_network_image.dart'; // For network images

// Import the PanelStateProvider
import '../widgets/panel_state_provider.dart';
import '../theme/mouzika_tokens.dart';

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

// Helper class for seek bar data
class PositionData {
  final Duration position;
  final Duration bufferedPosition;
  final Duration duration;

  PositionData(this.position, this.bufferedPosition, this.duration);
}

class _NowPlayingScreenState extends State<NowPlayingScreen>
    with SingleTickerProviderStateMixin {
  final AudioPlayer _audioPlayer = AudioPlayerManager().audioPlayer;
  late Stream<PositionData> _positionDataStream;
  final BehaviorSubject<PositionData> _positionData = BehaviorSubject();
  StreamSubscription<PositionData>? _positionSub;
  StreamSubscription<PlaybackEvent>? _playbackSub;
  StreamSubscription<MediaItem?>? _mediaSub;
  bool _isInitialized = false;
  bool _hasError = false;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  // Create a distinct stream for MediaItem changes
  late final Stream<MediaItem?> _mediaItemStream = _audioPlayer
      .sequenceStateStream
      .map((state) => state.currentSource?.tag as MediaItem?)
      .distinct(
        (prev, next) => prev?.id == next?.id && prev?.artUri == next?.artUri,
      ); // Only emit when ID or artUri changes

  @override
  void initState() {
    super.initState();
    _initializePlayer();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.2, 0.8, curve: Curves.easeOutCubic),
      ),
    );

    _setupListeners();
  }

  Future<void> _initializePlayer() async {
    try {
      // Combine streams for seek bar
      _positionDataStream = _positionData.stream;
      _positionSub =
          Rx.combineLatest3<Duration, Duration, Duration?, PositionData>(
            _audioPlayer.positionStream,
            _audioPlayer.bufferedPositionStream,
            _audioPlayer.durationStream,
            (position, bufferedPosition, duration) => PositionData(
              position,
              bufferedPosition,
              duration ?? Duration.zero,
            ),
          ).listen(_positionData.add, onError: _positionData.addError);

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _hasError = true;
        });
      }
    }
  }

  void _setupListeners() {
    _playbackSub = _audioPlayer.playbackEventStream.listen(
      (event) {},
      onError: (Object e, StackTrace st) {
        if (mounted) {
          setState(() {
            _hasError = true;
          });
        }
      },
    );

    // Listen for distinct MediaItem changes to reset animation if needed
    _mediaSub = _mediaItemStream.listen((item) {
      if (item != null && mounted) {
        _animationController.reset();
        _animationController.forward();
      }
    });
  }

  @override
  void dispose() {
    _playbackSub?.cancel();
    _mediaSub?.cancel();
    _positionSub?.cancel();
    _positionData.close();
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Get panel state from provider
    final isPanelOpen = PanelStateProvider.of(context)?.isPanelOpen ?? false;

    if (_hasError) {
      return _buildErrorState(isDark);
    }

    if (!_isInitialized) {
      return _buildLoadingState(isDark);
    }

    // Use StreamBuilder listening to the distinct MediaItem stream
    return StreamBuilder<MediaItem?>(
      stream: _mediaItemStream,
      builder: (context, snapshot) {
        final mediaItem = snapshot.data;

        // If no mediaItem, show empty state
        if (mediaItem == null) {
          return _buildEmptyState(isDark);
        }

        // Build the main UI using the mediaItem
        // This part only rebuilds when mediaItem changes
        return Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surface,
          body: Container(
            color: Theme.of(context).colorScheme.surface,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20.0,
                  vertical: 12.0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _buildHeader(
                      isDark,
                      isPanelOpen,
                    ), // Pass isPanelOpen to header
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final textScaler = MediaQuery.textScalerOf(context);
                          // Reserve two title lines, one artist line and spacing.
                          // Short screens can still scroll without hiding controls.
                          final metadataHeight =
                              textScaler.scale(22) * 3 +
                              textScaler.scale(16) * 1.5 +
                              72;
                          final artworkHeight = (constraints.maxHeight -
                                  metadataHeight)
                              .clamp(64.0, 280.0);
                          return SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            child: Column(
                              children: [
                                const SizedBox(height: 16),
                                _buildSongInfo(
                                  mediaItem,
                                  isDark,
                                  artworkHeight,
                                ),
                                const SizedBox(height: 24),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    // Controls and Seekbar listen to their own streams
                    _buildPlayerControls(isDark),
                    const SizedBox(height: 16),
                    _buildSeekBar(),
                    const SizedBox(height: 8),
                    _buildVolumeControl(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(bool isDark, bool isPanelOpen) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          "NOW PLAYING",
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontFamily: 'BarlowCondensed',
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        // Only show playlist button when panel is open
        // Use Visibility widget to completely remove it from the widget tree when collapsed
        Visibility(
          visible: isPanelOpen,
          maintainSize: false,
          maintainAnimation: false,
          maintainState: false,
          child: IconButton(
            tooltip: 'Current playlist',
            icon: Icon(
              Icons.playlist_play,
              color: Theme.of(context).colorScheme.onSurface,
              size: 28,
            ),
            onPressed: () {
              _showCurrentPlaylist(isDark);
            },
          ),
        ),
      ],
    );
  }

  void _showCurrentPlaylist(bool isDark) {
    if (PlaybackCoordinator().hasActiveSession) {
      _showRemoteQueue();
      return;
    }
    final sourceType = AudioPlayerManager().currentSourceType;
    if (sourceType != SourceType.localPlaylist) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "Playlist view only available for local library playback.",
            style: GoogleFonts.poppins(),
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      return;
    }

    final currentPlaylistFiles = AudioPlayerManager().filePlaylist;
    final currentIndex = _audioPlayer.currentIndex ?? 0;

    if (currentPlaylistFiles.isEmpty) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
        side: BorderSide(width: MouzikaTokens.border),
      ),
      builder: (context) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Current Playlist',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontFamily: 'BarlowCondensed',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: currentPlaylistFiles.length,
                physics: const BouncingScrollPhysics(),
                itemBuilder: (context, index) {
                  final file = currentPlaylistFiles[index];
                  final fileName = file.path.split('/').last;
                  final source = _audioPlayer.sequence[index];
                  final songName =
                      (source.tag as MediaItem?)?.title ??
                      fileName
                          .replaceAll(RegExp(r'\.\w+$'), '')
                          .replaceAll('_', ' ');

                  final isPlaying = index == currentIndex;

                  return ListTile(
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color:
                            isPlaying
                                ? Theme.of(context).colorScheme.secondary
                                : Theme.of(context).colorScheme.surfaceVariant,
                        border: Border.all(
                          color: Theme.of(context).colorScheme.onSurface,
                          width: MouzikaTokens.border,
                        ),
                      ),
                      child: Icon(
                        isPlaying ? Icons.play_arrow : Icons.music_note,
                        color:
                            isPlaying
                                ? Theme.of(context).colorScheme.onSecondary
                                : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    title: Text(
                      songName,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontWeight:
                            isPlaying ? FontWeight.w800 : FontWeight.w500,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () {
                      _audioPlayer.seek(Duration.zero, index: index);
                      if (!_audioPlayer.playing) {
                        PlaybackCoordinator().play();
                      }
                      Navigator.pop(context);
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  void _showRemoteQueue() {
    final coordinator = PlaybackCoordinator();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder:
          (context) => SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.7,
              child: Column(
                children: [
                  ListTile(
                    title: const Text('Up next'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ValueListenableBuilder<bool>(
                          valueListenable: coordinator.shuffleEnabled,
                          builder:
                              (context, enabled, _) => IconButton(
                                tooltip: enabled ? 'Shuffle on' : 'Shuffle off',
                                icon: Icon(
                                  Icons.shuffle,
                                  color:
                                      enabled
                                          ? Theme.of(
                                            context,
                                          ).colorScheme.primary
                                          : null,
                                ),
                                onPressed: coordinator.toggleShuffle,
                              ),
                        ),
                        ValueListenableBuilder<LoopMode>(
                          valueListenable: coordinator.repeatMode,
                          builder:
                              (context, mode, _) => IconButton(
                                tooltip: 'Repeat ${mode.name}',
                                icon: Icon(
                                  mode == LoopMode.one
                                      ? Icons.repeat_one
                                      : Icons.repeat,
                                  color:
                                      mode == LoopMode.off
                                          ? null
                                          : Theme.of(
                                            context,
                                          ).colorScheme.primary,
                                ),
                                onPressed: coordinator.cycleRepeat,
                              ),
                        ),
                      ],
                    ),
                  ),
                  ValueListenableBuilder<String?>(
                    valueListenable: coordinator.playbackError,
                    builder:
                        (context, error, _) =>
                            error == null
                                ? const SizedBox.shrink()
                                : ListTile(
                                  title: Text(error),
                                  trailing: Wrap(
                                    children: [
                                      TextButton(
                                        onPressed: () async {
                                          try {
                                            await coordinator.retryCurrent();
                                          } catch (_) {
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'Retry failed.',
                                                  ),
                                                ),
                                              );
                                            }
                                          }
                                        },
                                        child: const Text('Retry'),
                                      ),
                                      TextButton(
                                        onPressed: coordinator.skipFailed,
                                        child: const Text('Skip'),
                                      ),
                                    ],
                                  ),
                                ),
                  ),
                  Expanded(
                    child: ValueListenableBuilder<List<QueueEntry>>(
                      valueListenable: coordinator.queue,
                      builder:
                          (context, entries, _) => ValueListenableBuilder<int>(
                            valueListenable: coordinator.currentIndex,
                            builder:
                                (
                                  context,
                                  current,
                                  _,
                                ) => ReorderableListView.builder(
                                  itemCount: entries.length,
                                  onReorder: (oldIndex, newIndex) {
                                    if (newIndex > oldIndex) newIndex--;
                                    coordinator.reorder(
                                      entries[oldIndex].id,
                                      newIndex,
                                    );
                                  },
                                  itemBuilder: (context, index) {
                                    final entry = entries[index];
                                    return ListTile(
                                      key: ValueKey(entry.id),
                                      leading: Icon(
                                        index == current
                                            ? Icons.graphic_eq
                                            : Icons.music_note,
                                      ),
                                      title: Text(
                                        entry.video.title,
                                        maxLines: 1,
                                      ),
                                      subtitle: Text(
                                        entry.automatic
                                            ? 'Suggested'
                                            : 'In your queue',
                                      ),
                                      trailing: IconButton(
                                        tooltip: 'Remove from queue',
                                        icon: const Icon(Icons.close),
                                        onPressed:
                                            () => coordinator.remove(entry.id),
                                      ),
                                    );
                                  },
                                ),
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }

  // This widget now only rebuilds when mediaItem changes
  Widget _buildSongInfo(
    MediaItem mediaItem,
    bool isDark,
    double maxArtworkHeight,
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

    final screenWidth = MediaQuery.of(context).size.width;
    final artSize = (screenWidth * 0.7).clamp(0.0, maxArtworkHeight);
    final theme = Theme.of(context);
    final title =
        mediaItem.title.trim().isEmpty ? 'Untitled track' : mediaItem.title;
    final artist =
        mediaItem.artist?.trim().isNotEmpty == true
            ? mediaItem.artist!
            : 'Unknown artist';

    return FadeTransition(
      opacity: _fadeAnimation,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Column(
          children: [
            Container(
              width: artSize,
              height: artSize,
              decoration: BoxDecoration(
                border: Border.all(
                  color: theme.colorScheme.onSurface,
                  width: MouzikaTokens.borderEmphasis,
                ),
                boxShadow: [
                  BoxShadow(
                    color: theme.colorScheme.onSurface,
                    offset: const Offset(
                      MouzikaTokens.shadowOffset,
                      MouzikaTokens.shadowOffset,
                    ),
                  ),
                ],
              ),
              child:
                  isLocalArt && localArtFile != null
                      ? Image.file(
                        localArtFile,
                        key: ValueKey(mediaItem.artUri.toString()),
                        fit: BoxFit.cover,
                        errorBuilder: (c, e, s) => _buildFallbackArt(isDark),
                      )
                      : mediaItem.artUri != null
                      ? CachedNetworkImage(
                        imageUrl: mediaItem.artUri.toString(),
                        key: ValueKey(mediaItem.artUri.toString()),
                        fit: BoxFit.cover,
                        placeholder:
                            (context, url) =>
                                _buildFallbackArt(isDark, isLoading: true),
                        errorWidget:
                            (context, url, error) => _buildFallbackArt(isDark),
                      )
                      : _buildFallbackArt(isDark),
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                title,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontFamily: 'BarlowCondensed',
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              artist,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // This widget listens to player state changes
  Widget _buildPlayerControls(bool isDark) {
    return StreamBuilder<PlayerState>(
      stream:
          _audioPlayer.playerStateStream.distinct(), // Use distinct here too
      builder: (context, snapshot) {
        final playerState = snapshot.data;
        final processingState =
            playerState?.processingState ?? ProcessingState.idle;
        final playing = playerState?.playing ?? false;
        final isBuffering =
            processingState == ProcessingState.buffering ||
            processingState == ProcessingState.loading;

        // Responsive layout for controls
        final screenWidth = MediaQuery.of(context).size.width;
        final isSmallScreen = screenWidth < 360;

        return isSmallScreen
            ? _buildCompactControls(isDark, playing, isBuffering)
            : _buildFullControls(isDark, playing, isBuffering);
      },
    );
  }

  Widget _buildCompactControls(bool isDark, bool playing, bool isBuffering) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildControlButton(
          icon: Icons.skip_previous,
          size: 36,
          color:
              _audioPlayer.hasPrevious
                  ? isDark
                      ? Colors.white
                      : Colors.black87
                  : isDark
                  ? Colors.white30
                  : Colors.black26,
          onPressed:
              _audioPlayer.hasPrevious
                  ? () {
                    PlaybackCoordinator().previous();
                    HapticFeedback.mediumImpact();
                  }
                  : null,
        ),
        const SizedBox(width: 16),
        Container(
          width: 70,
          height: 70,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.secondary,
            border: Border.all(
              color: Theme.of(context).colorScheme.onSurface,
              width: MouzikaTokens.borderEmphasis,
            ),
            boxShadow: [
              BoxShadow(
                color: Theme.of(context).colorScheme.onSurface,
                offset: const Offset(
                  MouzikaTokens.shadowOffset,
                  MouzikaTokens.shadowOffset,
                ),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap:
                  isBuffering
                      ? null
                      : () {
                        if (playing) {
                          PlaybackCoordinator().pause();
                        } else {
                          PlaybackCoordinator().play();
                        }
                        HapticFeedback.mediumImpact();
                      },
              child: Center(
                child:
                    isBuffering
                        ? const SizedBox(
                          width: 30,
                          height: 30,
                          child: CircularProgressIndicator(
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                            strokeWidth: 3,
                          ),
                        )
                        : Icon(
                          playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 40,
                        ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        _buildControlButton(
          icon: Icons.skip_next,
          size: 36,
          color:
              _audioPlayer.hasNext
                  ? isDark
                      ? Colors.white
                      : Colors.black87
                  : isDark
                  ? Colors.white30
                  : Colors.black26,
          onPressed:
              _audioPlayer.hasNext
                  ? () {
                    PlaybackCoordinator().next();
                    HapticFeedback.mediumImpact();
                  }
                  : null,
        ),
      ],
    );
  }

  Widget _buildFullControls(bool isDark, bool playing, bool isBuffering) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _buildControlButton(
          icon: Icons.replay_10,
          size: 32,
          color: isDark ? Colors.white70 : Colors.black54,
          onPressed: () {
            final position = _audioPlayer.position;
            final newPosition = position - const Duration(seconds: 10);
            _audioPlayer.seek(
              newPosition < Duration.zero ? Duration.zero : newPosition,
            );
            HapticFeedback.lightImpact();
          },
        ),
        _buildControlButton(
          icon: Icons.skip_previous,
          size: 36,
          color:
              _audioPlayer.hasPrevious
                  ? isDark
                      ? Colors.white
                      : Colors.black87
                  : isDark
                  ? Colors.white30
                  : Colors.black26,
          onPressed:
              _audioPlayer.hasPrevious
                  ? () {
                    PlaybackCoordinator().previous();
                    HapticFeedback.mediumImpact();
                  }
                  : null,
        ),
        Container(
          width: 70,
          height: 70,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.secondary,
            border: Border.all(
              color: Theme.of(context).colorScheme.onSurface,
              width: MouzikaTokens.borderEmphasis,
            ),
            boxShadow: [
              BoxShadow(
                color: Theme.of(context).colorScheme.onSurface,
                offset: const Offset(
                  MouzikaTokens.shadowOffset,
                  MouzikaTokens.shadowOffset,
                ),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap:
                  isBuffering
                      ? null
                      : () {
                        if (playing) {
                          PlaybackCoordinator().pause();
                        } else {
                          PlaybackCoordinator().play();
                        }
                        HapticFeedback.mediumImpact();
                      },
              child: Center(
                child:
                    isBuffering
                        ? const SizedBox(
                          width: 30,
                          height: 30,
                          child: CircularProgressIndicator(
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                            strokeWidth: 3,
                          ),
                        )
                        : Icon(
                          playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 40,
                        ),
              ),
            ),
          ),
        ),
        _buildControlButton(
          icon: Icons.skip_next,
          size: 36,
          color:
              _audioPlayer.hasNext
                  ? isDark
                      ? Colors.white
                      : Colors.black87
                  : isDark
                  ? Colors.white30
                  : Colors.black26,
          onPressed:
              _audioPlayer.hasNext
                  ? () {
                    PlaybackCoordinator().next();
                    HapticFeedback.mediumImpact();
                  }
                  : null,
        ),
        _buildControlButton(
          icon: Icons.forward_10,
          size: 32,
          color: isDark ? Colors.white70 : Colors.black54,
          onPressed: () {
            final position = _audioPlayer.position;
            final duration = _audioPlayer.duration ?? Duration.zero;
            final newPosition = position + const Duration(seconds: 10);
            _audioPlayer.seek(newPosition > duration ? duration : newPosition);
            HapticFeedback.lightImpact();
          },
        ),
      ],
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required double size,
    required Color color,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      icon: Icon(icon),
      iconSize: size,
      color: color,
      onPressed: onPressed,
      splashRadius: 24,
    );
  }

  Widget _buildSeekBar() {
    final theme = Theme.of(context);
    return StreamBuilder<PositionData>(
      stream: _positionDataStream,
      builder: (context, snapshot) {
        final positionData =
            snapshot.data ??
            PositionData(Duration.zero, Duration.zero, Duration.zero);

        return Column(
          children: [
            SliderTheme(
              data: SliderThemeData(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                activeTrackColor: theme.colorScheme.primary,
                inactiveTrackColor: theme.colorScheme.surfaceVariant,
                thumbColor: theme.colorScheme.primary,
                overlayColor: theme.colorScheme.primary.withOpacity(0.2),
              ),
              child: Slider(
                min: 0.0,
                max:
                    positionData.duration.inMilliseconds > 0
                        ? positionData.duration.inMilliseconds.toDouble()
                        : 1,
                value:
                    positionData.position.inMilliseconds
                        .toDouble()
                        .clamp(
                          0.0,
                          positionData.duration.inMilliseconds.toDouble(),
                        )
                        .toDouble(),
                onChanged:
                    positionData.duration.inMilliseconds > 0
                        ? (value) {
                          _audioPlayer.seek(
                            Duration(milliseconds: value.round()),
                          );
                        }
                        : null,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _formatDuration(positionData.position),
                    style: theme.textTheme.labelSmall,
                  ),
                  Text(
                    _formatDuration(positionData.duration),
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildVolumeControl() {
    final theme = Theme.of(context);
    return StreamBuilder<double>(
      stream: _audioPlayer.volumeStream,
      builder: (context, snapshot) {
        final volume = snapshot.data ?? 1.0;

        return Row(
          children: [
            IconButton(
              tooltip: volume <= 0 ? 'Unmute' : 'Mute',
              icon: Icon(
                volume <= 0 ? Icons.volume_off : Icons.volume_down,
                color: theme.colorScheme.onSurface,
                size: 20,
              ),
              onPressed: () {
                _audioPlayer.setVolume(volume <= 0 ? 1.0 : 0.0);
              },
            ),
            Expanded(
              child: SliderTheme(
                data: SliderThemeData(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 5,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 12,
                  ),
                  activeTrackColor: theme.colorScheme.primary,
                  inactiveTrackColor: theme.colorScheme.surfaceVariant,
                  thumbColor: theme.colorScheme.primary,
                  overlayColor: theme.colorScheme.primary.withOpacity(0.2),
                ),
                child: Slider(
                  min: 0.0,
                  max: 1.0,
                  value: volume.clamp(0.0, 1.0).toDouble(),
                  onChanged: (value) {
                    _audioPlayer.setVolume(value);
                  },
                ),
              ),
            ),
            IconButton(
              tooltip: 'Set volume to maximum',
              icon: Icon(
                Icons.volume_up,
                color: theme.colorScheme.onSurface,
                size: 20,
              ),
              onPressed: () {
                _audioPlayer.setVolume(1.0);
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildFallbackArt(bool isDark, {bool isLoading = false}) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Theme.of(context).primaryColor.withOpacity(0.7),
            Theme.of(context).primaryColor,
          ],
        ),
      ),
      child: Center(
        child:
            isLoading
                ? CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isDark ? Colors.white70 : Colors.white,
                  ),
                )
                : Icon(
                  Icons.music_note,
                  size: 80,
                  color: isDark ? Colors.white30 : Colors.white70,
                ),
      ),
    );
  }

  Widget _buildErrorState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 80,
            color: isDark ? Colors.red[300] : Colors.red,
          ),
          const SizedBox(height: 16),
          Text(
            "Error loading player",
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "Please try again later",
            style: GoogleFonts.poppins(
              fontSize: 16,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 60,
            height: 60,
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(
                Theme.of(context).primaryColor,
              ),
              strokeWidth: 3,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            "Loading player...",
            style: GoogleFonts.poppins(
              fontSize: 18,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.music_off,
            size: 80,
            color: isDark ? Colors.grey[600] : Colors.grey[400],
          ),
          const SizedBox(height: 16),
          Text(
            "No music playing",
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "Select a song to start listening",
            style: GoogleFonts.poppins(
              fontSize: 16,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = twoDigits(duration.inHours);
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));

    return duration.inHours > 0
        ? '$hours:$minutes:$seconds'
        : '$minutes:$seconds';
  }
}
