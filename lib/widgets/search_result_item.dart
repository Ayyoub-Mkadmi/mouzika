import 'package:flutter/material.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';

import '../models/video_result.dart';
import '../services/personal_library.dart';
import '../services/playback_coordinator.dart';
import '../theme/mouzika_tokens.dart';

/// A compact, overflow-safe search result card.
///
/// Supports visual states: default, loading (stream preparing), downloading,
/// downloaded, and playing. Includes micro-animations on tap.
class SearchResultItem extends StatefulWidget {
  final VideoResult video;
  final int index;
  final Function(VideoResult) onDownload;
  final Function(VideoResult) onPlay;
  final bool isDownloading;
  final bool isDownloaded;
  final bool isStreamLoading; // true when this song is being streamed
  final double downloadProgress; // 0.0 – 1.0

  const SearchResultItem({
    super.key,
    required this.video,
    required this.index,
    required this.onDownload,
    required this.onPlay,
    this.isDownloading = false,
    this.isDownloaded = false,
    this.isStreamLoading = false,
    this.downloadProgress = 0.0,
  });

  @override
  State<SearchResultItem> createState() => _SearchResultItemState();
}

class _SearchResultItemState extends State<SearchResultItem>
    with SingleTickerProviderStateMixin {
  late AnimationController _tapController;
  late Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _tapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnim = Tween<double>(
      begin: 1.0,
      end: 0.96,
    ).animate(CurvedAnimation(parent: _tapController, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _tapController.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails _) => _tapController.forward();
  void _onTapUp(TapUpDetails _) => _tapController.reverse();
  void _onTapCancel() => _tapController.reverse();

  String _progressLabel(double p) {
    if (p < 0.05) return 'Preparing...';
    if (p < 0.70) return 'Downloading...';
    if (p < 0.90) return 'Almost done...';
    return 'Saving...';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return AnimationConfiguration.staggeredList(
      position: widget.index,
      duration: const Duration(milliseconds: 375),
      child: SlideAnimation(
        verticalOffset: 40.0,
        child: FadeInAnimation(
          child: AnimatedBuilder(
            animation: _scaleAnim,
            builder:
                (context, child) =>
                    Transform.scale(scale: _scaleAnim.value, child: child),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border.all(
                  color:
                      widget.isStreamLoading
                          ? primary
                          : theme.colorScheme.onSurface,
                  width:
                      widget.isStreamLoading
                          ? MouzikaTokens.borderEmphasis
                          : MouzikaTokens.border,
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
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => widget.onPlay(widget.video),
                  onTapDown: _onTapDown,
                  onTapUp: _onTapUp,
                  onTapCancel: _onTapCancel,
                  child: Semantics(
                    button: true,
                    label: 'Play ${widget.video.title}',
                    value: widget.isStreamLoading ? 'Preparing to play' : null,
                    child: Padding(
                      padding: const EdgeInsets.all(MouzikaTokens.space3),
                      child: Row(
                        children: [
                          _buildThumbnail(theme, primary),
                          const SizedBox(width: MouzikaTokens.space3),
                          Expanded(child: _buildInfo(theme)),
                          const SizedBox(width: MouzikaTokens.space2),
                          ValueListenableBuilder<int>(
                            valueListenable: PersonalLibrary.instance.revision,
                            builder:
                                (context, _, __) => IconButton(
                                  tooltip:
                                      PersonalLibrary.instance.isLiked(
                                            widget.video.videoId,
                                          )
                                          ? 'Unlike ${widget.video.title}'
                                          : 'Like ${widget.video.title}',
                                  icon: Icon(
                                    PersonalLibrary.instance.isLiked(
                                          widget.video.videoId,
                                        )
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                    color: primary,
                                  ),
                                  onPressed: () async {
                                    try {
                                      await PersonalLibrary.instance.toggleLike(
                                        widget.video,
                                      );
                                    } catch (_) {
                                      if (context.mounted)
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Could not save like. Try again.',
                                            ),
                                          ),
                                        );
                                    }
                                  },
                                ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Queue actions',
                            itemBuilder:
                                (_) => const [
                                  PopupMenuItem(
                                    value: 'next',
                                    child: Text('Play next'),
                                  ),
                                  PopupMenuItem(
                                    value: 'later',
                                    child: Text('Add to queue'),
                                  ),
                                ],
                            onSelected: (action) async {
                              try {
                                await PlaybackCoordinator().enqueue(
                                  widget.video,
                                  playNext: action == 'next',
                                );
                              } catch (_) {
                                if (context.mounted)
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Could not add to queue. Try again.',
                                      ),
                                    ),
                                  );
                              }
                            },
                          ),
                          _buildActions(theme, primary),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnail(ThemeData theme, Color primary) {
    return Stack(
      children: [
        Container(
          width: 110,
          height: 70,
          decoration: BoxDecoration(
            border: Border.all(
              color: theme.colorScheme.onSurface,
              width: MouzikaTokens.border,
            ),
            boxShadow: [
              BoxShadow(
                color: theme.colorScheme.onSurface,
                offset: const Offset(2, 2),
              ),
            ],
          ),
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  widget.video.thumbnailUrl,
                  fit: BoxFit.cover,
                  errorBuilder:
                      (_, __, ___) => Container(
                        color: theme.colorScheme.secondary,
                        child: Icon(
                          Icons.music_note_rounded,
                          color: theme.colorScheme.onSecondary,
                        ),
                      ),
                ),
                Positioned(
                  bottom: 4,
                  right: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    color: theme.colorScheme.onSurface,
                    child: Text(
                      widget.video.duration,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.surface,
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Stream loading indicator overlay on thumbnail
        if (widget.isStreamLoading)
          Positioned.fill(
            child: Container(
              color: theme.colorScheme.onSurface.withOpacity(0.78),
              child: Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: theme.colorScheme.surface,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildInfo(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.video.title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(
              Icons.person_outline_rounded,
              size: 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 3),
            Expanded(
              child: Text(
                widget.video.channelTitle.isNotEmpty
                    ? widget.video.channelTitle
                    : "YouTube Music",
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        // Download progress inline
        if (widget.isDownloading) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.zero,
                  child: LinearProgressIndicator(
                    value:
                        widget.downloadProgress > 0
                            ? widget.downloadProgress
                            : null,
                    minHeight: 3,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    color: Theme.of(context).primaryColor,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _progressLabel(widget.downloadProgress),
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 9,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildActions(ThemeData theme, Color primary) {
    return SizedBox(
      width: MouzikaTokens.controlTarget,
      height: MouzikaTokens.controlTarget,
      child: Semantics(
        label:
            widget.isDownloaded
                ? 'Downloaded'
                : widget.isDownloading
                ? 'Downloading ${widget.video.title}'
                : 'Download ${widget.video.title}',
        liveRegion: widget.isDownloading,
        child:
            widget.isDownloading
                ? Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.square(
                      dimension: 34,
                      child: CircularProgressIndicator(
                        value:
                            widget.downloadProgress > 0
                                ? widget.downloadProgress
                                : null,
                        strokeWidth: 3,
                        color: primary,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                      ),
                    ),
                    Text(
                      '${(widget.downloadProgress * 100).toInt()}%',
                      style: theme.textTheme.labelSmall?.copyWith(fontSize: 8),
                    ),
                  ],
                )
                : widget.isDownloaded
                ? Tooltip(
                  message: 'Downloaded',
                  child: Icon(
                    Icons.check_circle_rounded,
                    color: theme.colorScheme.tertiary,
                    size: 26,
                  ),
                )
                : IconButton(
                  tooltip: 'Download ${widget.video.title}',
                  onPressed: () => widget.onDownload(widget.video),
                  icon: const Icon(Icons.download_rounded),
                ),
      ),
    );
  }
}
