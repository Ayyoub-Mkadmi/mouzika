import 'package:flutter/material.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/video_result.dart';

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
    _scaleAnim = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(parent: _tapController, curve: Curves.easeInOut),
    );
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;

    return AnimationConfiguration.staggeredList(
      position: widget.index,
      duration: const Duration(milliseconds: 375),
      child: SlideAnimation(
        verticalOffset: 40.0,
        child: FadeInAnimation(
          child: AnimatedBuilder(
            animation: _scaleAnim,
            builder: (context, child) => Transform.scale(
              scale: _scaleAnim.value,
              child: child,
            ),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 300),
              opacity: widget.isStreamLoading ? 0.7 : 1.0,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: widget.isStreamLoading
                        ? (isDark
                            ? [primary.withOpacity(0.15), primary.withOpacity(0.08)]
                            : [primary.withOpacity(0.08), primary.withOpacity(0.03)])
                        : (isDark
                            ? [Colors.grey[850]!, Colors.grey[800]!]
                            : [Colors.white, Colors.grey[50]!]),
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: widget.isStreamLoading
                      ? Border.all(color: primary.withOpacity(0.3), width: 1.5)
                      : null,
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? Colors.black.withOpacity(0.25)
                          : Colors.grey.withOpacity(0.15),
                      spreadRadius: 0,
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => widget.onPlay(widget.video),
                    onTapDown: _onTapDown,
                    onTapUp: _onTapUp,
                    onTapCancel: _onTapCancel,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          // Thumbnail
                          _buildThumbnail(isDark, primary),
                          const SizedBox(width: 12),
                          // Title + channel
                          Expanded(child: _buildInfo(isDark)),
                          const SizedBox(width: 8),
                          // Action buttons
                          _buildActions(isDark, primary),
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

  Widget _buildThumbnail(bool isDark, Color primary) {
    return Stack(
      children: [
        Container(
          width: 110,
          height: 70,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.15),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  widget.video.thumbnailUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    color: isDark ? Colors.grey[700] : Colors.grey[200],
                    child: Icon(Icons.music_note_rounded,
                        color: isDark ? Colors.grey[400] : Colors.grey),
                  ),
                ),
                // Duration badge
                Positioned(
                  bottom: 4,
                  right: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.75),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      widget.video.duration,
                      style: GoogleFonts.poppins(
                        color: Colors.white,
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
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: Colors.black.withOpacity(0.4),
              ),
              child: Center(
                child: SizedBox(
                  width: 28, height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildInfo(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.video.title,
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: 13,
            color: isDark ? Colors.white : Colors.black87,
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
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
            const SizedBox(width: 3),
            Expanded(
              child: Text(
                widget.video.channelTitle.isNotEmpty
                    ? widget.video.channelTitle
                    : "YouTube Music",
                style: GoogleFonts.poppins(
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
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
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: widget.downloadProgress > 0
                        ? widget.downloadProgress
                        : null,
                    minHeight: 3,
                    backgroundColor:
                        isDark ? Colors.grey[700] : Colors.grey[200],
                    color: Theme.of(context).primaryColor,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _progressLabel(widget.downloadProgress),
                style: GoogleFonts.poppins(
                  fontSize: 9,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildActions(bool isDark, Color primary) {
    return SizedBox(
      width: 40,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Download / Downloaded indicator
          if (widget.isDownloading)
            SizedBox(
              width: 32, height: 32,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: widget.downloadProgress > 0
                        ? widget.downloadProgress
                        : null,
                    strokeWidth: 2,
                    color: primary,
                    backgroundColor: isDark ? Colors.grey[700] : Colors.grey[300],
                  ),
                  Text(
                    '${(widget.downloadProgress * 100).toInt()}%',
                    style: GoogleFonts.poppins(
                      fontSize: 7,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.grey[700],
                    ),
                  ),
                ],
              ),
            )
          else if (widget.isDownloaded)
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.green.withOpacity(0.12),
              ),
              child: const Icon(Icons.check_rounded, color: Colors.green, size: 18),
            )
          else
            _buildIconButton(
              Icons.download_rounded,
              primary.withOpacity(0.7),
              () => widget.onDownload(widget.video),
            ),
          const SizedBox(height: 6),
          // Play button
          _buildIconButton(
            Icons.play_arrow_rounded,
            Colors.green,
            () => widget.onPlay(widget.video),
          ),
        ],
      ),
    );
  }

  Widget _buildIconButton(IconData icon, Color color, VoidCallback onPressed) {
    return SizedBox(
      width: 32, height: 32,
      child: IconButton(
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(),
        iconSize: 22,
        icon: Icon(icon, color: color),
        onPressed: onPressed,
      ),
    );
  }
}
