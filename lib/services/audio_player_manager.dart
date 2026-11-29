import 'dart:async';
import 'package:flutter/foundation.dart';
import 'playback_requests.dart';
import 'stream_loading_state.dart';
import 'dart:io';
import 'package:just_audio/just_audio.dart';
import 'package:audio_service/audio_service.dart'; // Keep for MediaItem tag
import 'package:hive/hive.dart'; // Import Hive for Track lookup
import '../models/track.dart'; // Import Track model
import 'listening_history.dart';

class AudioPlayerManager {
  static final AudioPlayerManager _instance = AudioPlayerManager._internal();

  factory AudioPlayerManager() => _instance;

  final AudioPlayer _audioPlayer = AudioPlayer();
  final PlaybackRequests requests = PlaybackRequests();
  final ValueNotifier<int> selection = ValueNotifier(0);

  int beginSelection() {
    final request = requests.begin();
    StreamLoadingState().stopLoading();
    selection.value = request;
    return request;
  }

  // Keep track of the current source type (playlist or single)
  SourceType _currentSourceType = SourceType.none;
  ConcatenatingAudioSource? _playlistSource; // Make nullable
  List<File> _filePlaylist = [];

  AudioPlayer get audioPlayer => _audioPlayer;
  List<File> get filePlaylist => _filePlaylist;
  SourceType get currentSourceType => _currentSourceType;
  ConcatenatingAudioSource? get playlistSource => _playlistSource;

  AudioPlayerManager._internal();

  // Method for setting a playlist of local files
  Future<void> setPlaylist(
    List<File> files, {
    int initialIndex = 0,
    bool playWhenReady = false,
  }) async {
    if (files.isEmpty || initialIndex < 0 || initialIndex >= files.length) {
      throw ArgumentError('Playlist must contain the selected track');
    }
    final request = beginSelection();

    // Ensure the tracks box is open
    final trackBox =
        Hive.isBoxOpen('tracks')
            ? Hive.box<Track>('tracks')
            : await Hive.openBox<Track>('tracks');

    final tracksByPath = {
      for (final track in trackBox.values) track.mp3Path: track,
    };
    final audioSources =
        files.map((file) {
          final fileName = file.uri.pathSegments.last.replaceFirst(
            RegExp(r'\.(mp3|m4a)$', caseSensitive: false),
            '',
          );
          final track = tracksByPath[file.path];
          // Create MediaItem with artwork if available
          return AudioSource.uri(
            Uri.file(file.path),
            tag: MediaItem(
              id: file.path, // Use file path as unique ID
              album: 'Local Files',
              title: track?.title ?? fileName,
              artist: 'Unknown Artist',
              // Set artUri if we have a valid thumbnail path
              artUri:
                  track != null &&
                          track.thumbPath.isNotEmpty &&
                          File(track.thumbPath).existsSync()
                      ? Uri.file(track.thumbPath)
                      : null,
            ),
          );
        }).toList();

    final playlist = ConcatenatingAudioSource(children: audioSources);
    await requests.run(request, () async {
      await _audioPlayer.pause();
      if (!requests.isCurrent(request)) return;
      _filePlaylist = List.unmodifiable(files);
      _playlistSource = playlist;
      _currentSourceType = SourceType.localPlaylist;
      await _audioPlayer.setAudioSource(playlist, initialIndex: initialIndex);
      if (requests.isCurrent(request) && playWhenReady) play();
    });
  }

  Future<bool> setStreamPlaylist(
    ConcatenatingAudioSource playlist, {
    required int request,
    int initialIndex = 0,
  }) {
    return requests.run(request, () async {
      await _audioPlayer.pause();
      if (!requests.isCurrent(request)) return;
      _filePlaylist = [];
      _playlistSource = playlist;
      _currentSourceType = SourceType.streamPlaylist;
      await _audioPlayer.setAudioSource(playlist, initialIndex: initialIndex);
    });
  }

  Future<void> setAudioSource(AudioSource source) async {
    final request = beginSelection();
    await requests.run(request, () async {
      await _audioPlayer.pause();
      if (!requests.isCurrent(request)) return;
      _filePlaylist = [];
      _playlistSource = null;
      _currentSourceType = SourceType.singleSource;
      await _audioPlayer.setAudioSource(source);
    });
  }

  void play() {
    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 300),
        ListeningHistory.instance.recordCurrent,
      ),
    );
    // play() completes when playback finishes, so it must not block commands.
    unawaited(
      _audioPlayer.play().catchError((Object error, StackTrace stack) {
        debugPrint('Playback failed: $error');
      }),
    );
  }

  void pause() => _audioPlayer.pause();

  Future<void> dispose() async {
    await _audioPlayer.dispose();
  }
}

// Enum to track the type of source currently loaded
enum SourceType { none, localPlaylist, singleSource, streamPlaylist }
