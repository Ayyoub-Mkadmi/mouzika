import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../theme/mouzika_tokens.dart';

class TrackArtwork extends StatelessWidget {
  const TrackArtwork({
    super.key,
    this.localPath,
    this.networkUrl,
    required this.size,
    this.border = true,
    this.useCachedNetworkImage = false,
  });

  final String? localPath;
  final String? networkUrl;
  final double size;
  final bool border;
  final bool useCachedNetworkImage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget image;
    final path = localPath;
    if (path != null && path.isNotEmpty && File(path).existsSync()) {
      image = Image.file(
        File(path),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _fallback(theme),
      );
    } else if (networkUrl != null && networkUrl!.isNotEmpty) {
      image =
          useCachedNetworkImage
              ? CachedNetworkImage(
                imageUrl: networkUrl!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                placeholder: (_, __) => _fallback(theme),
                errorWidget: (_, __, ___) => _fallback(theme),
              )
              : Image.network(
                networkUrl!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return _fallback(theme, isLoading: true);
                },
                errorBuilder: (_, __, ___) => _fallback(theme),
              );
    } else {
      image = _fallback(theme);
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border:
            border
                ? Border.all(
                  color: theme.colorScheme.onSurface,
                  width: MouzikaTokens.border,
                )
                : null,
        boxShadow:
            border
                ? [
                  BoxShadow(
                    color: theme.colorScheme.onSurface,
                    offset: const Offset(2, 2),
                  ),
                ]
                : null,
      ),
      child: ClipRect(child: image),
    );
  }

  Widget _fallback(ThemeData theme, {bool isLoading = false}) {
    return ColoredBox(
      color: theme.colorScheme.secondary,
      child: Center(
        child:
            isLoading
                ? SizedBox.square(
                  dimension: size * 0.3,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.colorScheme.onSecondary,
                  ),
                )
                : Icon(
                  Icons.music_note_rounded,
                  size: size * 0.4,
                  color: theme.colorScheme.onSecondary,
                ),
      ),
    );
  }
}
