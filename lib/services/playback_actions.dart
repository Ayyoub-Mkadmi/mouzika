import 'dart:io';
import 'package:flutter/material.dart';
import 'audio_player_manager.dart';

Future<void> playLocalTracks(
  BuildContext context,
  List<File> files, {
  int initialIndex = 0,
}) async {
  try {
    await AudioPlayerManager().setPlaylist(
      files,
      initialIndex: initialIndex,
      playWhenReady: true,
    );
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Could not open this song. Check that the download is available.',
        ),
      ),
    );
  }
}
