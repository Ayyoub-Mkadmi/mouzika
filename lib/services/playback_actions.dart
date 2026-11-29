import 'dart:io';
import 'package:flutter/material.dart';
import 'playback_coordinator.dart';

Future<void> playLocalTracks(
  BuildContext context,
  List<File> files, {
  int initialIndex = 0,
}) async {
  try {
    await PlaybackCoordinator().startFiles(files, initialIndex: initialIndex);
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
