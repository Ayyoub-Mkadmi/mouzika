import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/video_result.dart';
import '../services/recommendation_service.dart';
import '../services/api_service.dart';
import '../theme/mouzika_tokens.dart';
import 'design_system/mouzika_section_heading.dart';
import 'design_system/track_artwork.dart';

class RecommendationsSection extends StatefulWidget {
  final Function(VideoResult) onPlay;
  final Future<void> Function(VideoResult) onDownload;

  const RecommendationsSection({
    super.key,
    required this.onPlay,
    required this.onDownload,
  });

  @override
  State<RecommendationsSection> createState() => RecommendationsSectionState();
}

class RecommendationsSectionState extends State<RecommendationsSection> {
  List<VideoResult> _recommendations = [];
  final Set<String> _downloadingIds = {};
  bool _isLoading = true;
  bool _hasError = false;
  String? _activeAlbum;
  List<VideoResult> _albumTracks = [];
  final Map<String, Future<String?>> _albumCovers = {};
  final Map<String, Future<List<VideoResult>>> _albumSearches = {};
  final List<Future<void>> _coverLanes = [Future.value(), Future.value()];
  int _nextCoverLane = 0;

  Future<List<VideoResult>> _searchAlbumTheme(String query) {
    return _albumSearches.putIfAbsent(query, () async {
      try {
        return await ApiService.searchVideos(query);
      } catch (_) {
        _albumSearches.remove(query);
        rethrow;
      }
    });
  }

  Future<String?> _coverFor(String query) =>
      _albumCovers.putIfAbsent(query, () async {
        final lane = _nextCoverLane++ % _coverLanes.length;
        await _coverLanes[lane];
        final done = Completer<void>();
        _coverLanes[lane] = done.future;
        try {
          final results = await _searchAlbumTheme(query);
          return results.isEmpty ? null : results.first.thumbnailUrl;
        } catch (_) {
          _albumCovers.remove(query);
          return null;
        } finally {
          done.complete();
        }
      });
  @override
  void initState() {
    super.initState();
    _loadRecommendations();
  }

  Future<void> _loadRecommendations({bool forceRefresh = false}) async {
    if (!mounted) return;

    // Only show full loading state on initial load (no existing results)
    final isInitialLoad = _recommendations.isEmpty;

    setState(() {
      _isLoading = isInitialLoad;
      _hasError = false;
    });

    try {
      final results = await RecommendationService().getRecommendations(
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        // Only replace if we got results; keep old ones if API returned empty
        if (results.isNotEmpty) {
          _recommendations = results;
        }
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        // Only show error if we have no existing results to fall back on
        _hasError = _recommendations.isEmpty;
      });
    }
  }

  void refresh() => _loadRecommendations(forceRefresh: true);

  Future<void> _download(VideoResult video) async {
    if (!_downloadingIds.add(video.videoId)) return;
    setState(() {});
    try {
      await widget.onDownload(video);
    } finally {
      _downloadingIds.remove(video.videoId);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(),
        if (_isLoading)
          _buildShimmerList(isDark)
        else if (_hasError)
          _buildErrorChip(isDark)
        else
          _buildRecommendationList(isDark),
        _buildAlbumPicks(),
      ],
    );
  }

  Widget _buildHeader() {
    return MouzikaSectionHeading(
      title: 'Made for your mood · Tunisia',
      actionLabel: _isLoading ? null : 'Refresh',
      onAction:
          _isLoading
              ? null
              : () {
                HapticFeedback.lightImpact();
                _loadRecommendations(forceRefresh: true);
              },
    );
  }

  Future<void> _openAlbum(String query) async {
    setState(() {
      _activeAlbum = query;
      _albumTracks = [];
    });
    try {
      final results = await _searchAlbumTheme(query);
      if (mounted && _activeAlbum == query)
        setState(() => _albumTracks = results.take(8).toList());
    } catch (_) {
      if (mounted && _activeAlbum == query) setState(() => _activeAlbum = null);
    }
  }

  Widget _buildAlbumPicks() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final picks = RecommendationService().albumSuggestions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const MouzikaSectionHeading(title: 'Explore Tunisian sounds'),
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = MouzikaTokens.space2;
            const horizontal = MouzikaTokens.space4;
            final width =
                (constraints.maxWidth - horizontal * 2 - spacing * 3) / 4;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: horizontal),
              child: Wrap(
                spacing: spacing,
                runSpacing: MouzikaTokens.space3,
                children: [
                  for (final pick in picks)
                    SizedBox(
                      width: width,
                      child: InkWell(
                        onTap: () => _openAlbum(pick.$2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: width,
                              height: width,
                              decoration: BoxDecoration(
                                color: colors.secondaryContainer,
                                border: Border.all(
                                  color: colors.onSurface,
                                  width: MouzikaTokens.border,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: colors.onSurface,
                                    offset: const Offset(2, 2),
                                  ),
                                ],
                              ),
                              child: ClipRect(
                                child: FutureBuilder<String?>(
                                  future: _coverFor(pick.$2),
                                  builder:
                                      (context, snapshot) =>
                                          snapshot.data == null
                                              ? Icon(
                                                Icons.album_outlined,
                                                color: colors.onSurface,
                                              )
                                              : TrackArtwork(
                                                networkUrl: snapshot.data,
                                                size: width,
                                                border: false,
                                                useCachedNetworkImage: true,
                                              ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              pick.$1,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: colors.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        if (_activeAlbum != null) ...[
          Padding(
            padding: const EdgeInsets.all(MouzikaTokens.space4),
            child: Text(
              _activeAlbum!,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (_albumTracks.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Finding tracks?'),
            ),
          for (final track in _albumTracks)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MouzikaTokens.space4,
                vertical: MouzikaTokens.space1,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border.all(
                    color: colors.onSurface,
                    width: MouzikaTokens.border,
                  ),
                ),
                child: ListTile(
                  title: Text(track.title, maxLines: 1),
                  subtitle: Text(track.channelTitle, maxLines: 1),
                  leading: TrackArtwork(
                    networkUrl: track.thumbnailUrl,
                    size: 44,
                    useCachedNetworkImage: true,
                  ),
                  onTap: () => widget.onPlay(track),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildShimmerList(bool isDark) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 210,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: 4,
        itemBuilder: (context, index) {
          return Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    border: Border.all(
                      color: theme.colorScheme.onSurface,
                      width: MouzikaTokens.border,
                    ),
                  ),
                  child: Icon(
                    Icons.graphic_eq_rounded,
                    color: theme.colorScheme.onSurfaceVariant,
                    size: 36,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: 120,
                  height: 12,
                  color: theme.colorScheme.surfaceContainerHighest,
                ),
                const SizedBox(height: 6),
                Container(
                  width: 80,
                  height: 10,
                  color: theme.colorScheme.surfaceContainerHighest,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildErrorChip(bool isDark) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: InkWell(
        onTap: () => _loadRecommendations(forceRefresh: true),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border.all(
              color: theme.colorScheme.onSurface,
              width: MouzikaTokens.border,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 20,
                color: theme.colorScheme.error,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Couldn\'t load recommendations. Tap to retry.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Icon(
                Icons.refresh_rounded,
                size: 18,
                color: theme.colorScheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecommendationList(bool isDark) {
    final displayList = _recommendations;
    return SizedBox(
      height: 282,
      child: AnimationLimiter(
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: displayList.length,
          physics: const BouncingScrollPhysics(),
          itemBuilder: (context, index) {
            final video = displayList[index];
            return AnimationConfiguration.staggeredList(
              position: index,
              duration: const Duration(milliseconds: 400),
              child: SlideAnimation(
                horizontalOffset: 50.0,
                child: FadeInAnimation(
                  child: _buildRecommendationCard(video, isDark),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildRecommendationCard(VideoResult video, bool isDark) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 16),
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onPlay(video);
        },
        onLongPress: () {
          HapticFeedback.mediumImpact();
          _showDownloadSheet(video, isDark);
        },
        child: SizedBox(
          width: 150,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildThumbnail(video, isDark, 150, 150),
              const SizedBox(height: 10),
              Text(
                video.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : Colors.black87,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 5),
              Semantics(
                button: true,
                label: 'Save ${video.title} offline',
                child: InkWell(
                  onTap:
                      _downloadingIds.contains(video.videoId)
                          ? null
                          : () => _download(video),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 40),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondary,
                      border: Border.all(
                        color: theme.colorScheme.onSurface,
                        width: MouzikaTokens.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _downloadingIds.contains(video.videoId)
                              ? Icons.hourglass_bottom_rounded
                              : Icons.download_rounded,
                          size: 16,
                          color: theme.colorScheme.onSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _downloadingIds.contains(video.videoId)
                              ? 'Saving'
                              : 'Save offline',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.onSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (video.channelTitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  video.channelTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: isDark ? Colors.grey[500] : Colors.grey[600],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Grid card for expanded view — uses Material+InkWell so the
  /// download button gesture doesn't get swallowed by the parent.
  Widget _buildGridCard(VideoResult video, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color:
                isDark
                    ? Colors.black.withOpacity(0.3)
                    : Colors.black.withOpacity(0.08),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.lightImpact();
            widget.onPlay(video);
          },
          onLongPress: () {
            HapticFeedback.mediumImpact();
            _showDownloadSheet(video, isDark);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _buildThumbnailImage(video, isDark),
                      // Duration badge
                      Positioned(
                        bottom: 4,
                        right: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.75),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            video.duration,
                            style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        video.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : Colors.black87,
                          height: 1.3,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              video.channelTitle.isNotEmpty
                                  ? video.channelTitle
                                  : video.duration,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                fontSize: 10,
                                color:
                                    isDark
                                        ? Colors.grey[500]
                                        : Colors.grey[600],
                              ),
                            ),
                          ),
                          // Download button — wrapped in its own GestureDetector
                          // that stops the tap from reaching the parent InkWell.
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.mediumImpact();
                              widget.onDownload(video);
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.download_rounded,
                                size: 22,
                                color: Theme.of(context).primaryColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnail(
    VideoResult video,
    bool isDark,
    double width,
    double height,
  ) {
    final theme = Theme.of(context);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        border: Border.all(
          color: theme.colorScheme.onSurface,
          width: MouzikaTokens.border,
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
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildThumbnailImage(video, isDark),
            Positioned(
              bottom: 6,
              right: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                color: theme.colorScheme.onSurface,
                child: Text(
                  video.duration,
                  style: GoogleFonts.poppins(
                    color: theme.colorScheme.surface,
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
            // Play icon overlay
            Positioned(
              bottom: 6,
              left: 6,
              child: Container(
                padding: const EdgeInsets.all(4),
                color: theme.colorScheme.primary,
                child: Icon(
                  Icons.play_arrow_rounded,
                  color: theme.colorScheme.onPrimary,
                  size: 24,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThumbnailImage(VideoResult video, bool isDark) {
    return Image.network(
      video.thumbnailUrl,
      fit: BoxFit.cover,
      errorBuilder:
          (context, error, stackTrace) => Container(
            color: Theme.of(context).colorScheme.secondary,
            child: Icon(
              Icons.music_note_rounded,
              size: 40,
              color: Theme.of(context).colorScheme.onSecondary,
            ),
          ),
    );
  }

  void _showDownloadSheet(VideoResult video, bool isDark) {
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? Colors.grey[850] : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
        side: BorderSide(width: MouzikaTokens.border),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.grey[700] : Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    video.title,
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Theme.of(context).primaryColor.withOpacity(0.7),
                          Theme.of(context).primaryColor,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                    ),
                  ),
                  title: Text(
                    'Play Now',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  subtitle: Text(
                    'Stream from YouTube',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    widget.onPlay(video);
                  },
                ),
                ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.green.withOpacity(0.7), Colors.green],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.download_rounded,
                      color: Colors.white,
                    ),
                  ),
                  title: Text(
                    'Download',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  subtitle: Text(
                    'Save to your library',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _download(video);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
