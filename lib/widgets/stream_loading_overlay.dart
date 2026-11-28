import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/video_result.dart';

/// A premium glassmorphism loading overlay that replaces snackbars.
///
/// Shows album art with an animated progress ring, phase labels,
/// and a cancel button. Slides up from the bottom with a smooth animation.
class StreamLoadingOverlay extends StatefulWidget {
  final VideoResult video;
  final ValueNotifier<double> progress;
  final VoidCallback? onCancel;

  const StreamLoadingOverlay({
    super.key,
    required this.video,
    required this.progress,
    this.onCancel,
  });

  @override
  State<StreamLoadingOverlay> createState() => _StreamLoadingOverlayState();
}

class _StreamLoadingOverlayState extends State<StreamLoadingOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _slideController;
  late Animation<Offset> _slideAnim;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideController,
      curve: Curves.easeOutCubic,
    ));
    _fadeAnim = Tween<double>(begin: 0, end: 1).animate(CurvedAnimation(
      parent: _slideController,
      curve: const Interval(0, 0.6, curve: Curves.easeOut),
    ));
    _slideController.forward();
  }

  /// Call this to animate out before removing from tree
  Future<void> animateOut() async {
    await _slideController.reverse();
  }

  @override
  void dispose() {
    _slideController.dispose();
    super.dispose();
  }

  String _phaseLabel(double pct) {
    if (pct < 0.08) return 'Connecting...';
    if (pct < 0.95) return 'Downloading...';
    return 'Starting playback...';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: SlideTransition(
        position: _slideAnim,
        child: FadeTransition(
          opacity: _fadeAnim,
          child: Container(
            margin: const EdgeInsets.only(
              left: 12,
              right: 12,
              bottom: 8,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.grey[900]!.withOpacity(0.85)
                        : Colors.white.withOpacity(0.9),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withOpacity(0.08)
                          : Colors.grey.withOpacity(0.15),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.2),
                        blurRadius: 24,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: ValueListenableBuilder<double>(
                    valueListenable: widget.progress,
                    builder: (_, pct, __) => Row(
                      children: [
                        // Album art with progress ring
                        _buildArtWithProgress(pct, isDark, primary),
                        const SizedBox(width: 14),
                        // Info
                        Expanded(
                          child: Column(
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
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                widget.video.channelTitle.isNotEmpty
                                    ? widget.video.channelTitle
                                    : 'YouTube Music',
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 8),
                              // Progress bar + label
                              Row(
                                children: [
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(3),
                                      child: LinearProgressIndicator(
                                        value: pct > 0.05 ? pct : null,
                                        minHeight: 3,
                                        backgroundColor: isDark
                                            ? Colors.grey[700]
                                            : Colors.grey[200],
                                        valueColor:
                                            AlwaysStoppedAnimation(primary),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    pct > 0.08
                                        ? '${(pct * 100).toInt()}%'
                                        : '',
                                    style: GoogleFonts.poppins(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: primary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _phaseLabel(pct),
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  color: isDark
                                      ? Colors.grey[500]
                                      : Colors.grey[500],
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Cancel button
                        if (widget.onCancel != null)
                          IconButton(
                            onPressed: widget.onCancel,
                            icon: Icon(
                              Icons.close_rounded,
                              color: isDark ? Colors.grey[400] : Colors.grey[600],
                              size: 20,
                            ),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                          ),
                      ],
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

  Widget _buildArtWithProgress(double pct, bool isDark, Color primary) {
    return SizedBox(
      width: 56,
      height: 56,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Progress ring
          SizedBox(
            width: 56,
            height: 56,
            child: CircularProgressIndicator(
              value: pct > 0.05 ? pct : null,
              strokeWidth: 2.5,
              color: primary,
              backgroundColor: isDark
                  ? Colors.grey[700]!.withOpacity(0.5)
                  : Colors.grey[200]!.withOpacity(0.5),
            ),
          ),
          // Album art
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 44,
              height: 44,
              child: CachedNetworkImage(
                imageUrl: widget.video.thumbnailUrl,
                fit: BoxFit.cover,
                placeholder: (_, __) => Container(
                  color: primary.withOpacity(0.2),
                  child: Icon(Icons.music_note_rounded,
                      color: primary, size: 20),
                ),
                errorWidget: (_, __, ___) => Container(
                  color: primary.withOpacity(0.2),
                  child: Icon(Icons.music_note_rounded,
                      color: primary, size: 20),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
