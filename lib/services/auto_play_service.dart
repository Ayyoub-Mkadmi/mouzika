import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import '../models/video_result.dart';
import 'api_service.dart';
import 'audio_player_manager.dart';
import 'stream_resolver.dart';
import 'listening_history.dart';
import 'stream_loading_state.dart';

/// Bounded autoplay queue owned by the current playback selection.
class AutoPlayService {
  static final AutoPlayService _instance = AutoPlayService._internal();
  factory AutoPlayService() => _instance;
  AutoPlayService._internal() {
    _manager.selection.addListener(stopSession);
  }

  final AudioPlayerManager _manager = AudioPlayerManager();
  bool isEnabled = true;
  ConcatenatingAudioSource? _playlist;
  final List<VideoResult> _upcomingVideos = [];
  final Set<String> _playedIds = {};
  String _seedQuery = '';
  int? _request;
  bool _isFetching = false;
  final ValueNotifier<String?> upNextTitle = ValueNotifier(null);
  StreamSubscription<int?>? _indexSub;
  StreamSubscription<ProcessingState>? _stateSub;
  static const int _queueAhead = 2;

  bool _isCurrent(int request) =>
      _request == request && _manager.requests.isCurrent(request);

  Future<void> startSession(
    VideoResult seedVideo, {
    void Function(double progress)? onProgress,
  }) async {
    final request = _manager.beginSelection();
    _request = request;
    _playedIds.add(seedVideo.videoId);
    _seedQuery = _buildSeedQuery(seedVideo);
    final loading = StreamLoadingState();
    loading.startLoading(seedVideo);
    try {
      final source = await _source(seedVideo);
      if (!_isCurrent(request)) return;
      final playlist = ConcatenatingAudioSource(children: [source]);
      _playlist = playlist;
      final loaded = await _manager.setStreamPlaylist(
        playlist,
        request: request,
      );
      if (!loaded || !_isCurrent(request)) return;
      _manager.play();
      unawaited(ListeningHistory.instance.record(seedVideo));
      // Let playback settle before caching the latest selection for offline history.
      unawaited(
        Future<void>.delayed(const Duration(seconds: 8), () async {
          if (!_isCurrent(request)) return;
          try {
            await StreamResolver.resolve(seedVideo.videoId);
          } catch (_) {
            /* History stays usable online. */
          }
        }),
      );
      _setupListeners(request);
      if (isEnabled) unawaited(_enqueueNextSongs(request));
    } catch (error) {
      if (_isCurrent(request)) {
        StreamResolver.invalidate(seedVideo.videoId);
        debugPrint('Playback preparation failed (${error.runtimeType})');
        stopSession();
        // This request still owns the loading indicator on failure.
        loading.stopLoading();
        rethrow;
      }
    } finally {
      if (_isCurrent(request)) loading.stopLoading();
    }
  }

  Future<AudioSource> _source(VideoResult video) =>
      StreamResolver.playbackSource(
        video.videoId,
        tag: MediaItem(
          id: video.videoId,
          title: video.title,
          artUri: Uri.tryParse(video.thumbnailUrl),
          artist:
              video.channelTitle.isEmpty
                  ? 'Unknown Artist'
                  : video.channelTitle,
          extras: {'videoId': video.videoId},
        ),
      );

  void toggle() {
    isEnabled = !isEnabled;
    final request = _request;
    if (isEnabled && request != null) unawaited(_enqueueNextSongs(request));
  }

  /// Called immediately for every new local or streamed selection.
  void stopSession() {
    _request = null;
    _indexSub?.cancel();
    _stateSub?.cancel();
    _indexSub = null;
    _stateSub = null;
    _playlist = null;
    _upcomingVideos.clear();
    _playedIds.clear();
    _isFetching = false;
    upNextTitle.value = null;
  }

  bool get hasActiveSession => _playlist != null;
  int get queueLength => _playlist?.length ?? 0;

  void _updateUpNext() {
    final playlist = _playlist;
    final index = _manager.audioPlayer.currentIndex;
    upNextTitle.value =
        playlist != null && index != null && index + 1 < playlist.length
            ? ((playlist.children[index + 1] as IndexedAudioSource).tag
                    as MediaItem)
                .title
            : null;
  }

  void _setupListeners(int request) {
    _indexSub = _manager.audioPlayer.currentIndexStream.listen((_) {
      if (!_isCurrent(request)) return;
      _updateUpNext();
      if (isEnabled) unawaited(_enqueueNextSongs(request));
    });
    _stateSub = _manager.audioPlayer.processingStateStream.listen((state) {
      if (_isCurrent(request) &&
          state == ProcessingState.completed &&
          isEnabled) {
        unawaited(_enqueueNextSongs(request));
      }
    });
  }

  Future<void> _enqueueNextSongs(int request) async {
    final playlist = _playlist;
    if (!_isCurrent(request) || !isEnabled || _isFetching || playlist == null) {
      return;
    }
    _isFetching = true;
    try {
      if (_upcomingVideos.isEmpty) await _prefetchRelatedSongs(request);
      if (!_isCurrent(request) || !isEnabled) return;
      // Limit both attempts and queued audio; failed candidates cannot spin forever.
      var attempts = 0;
      while (_isCurrent(request) &&
          isEnabled &&
          _upcomingVideos.isNotEmpty &&
          attempts++ < 8) {
        final index = _manager.audioPlayer.currentIndex ?? 0;
        if (playlist.length - index - 1 >= _queueAhead) break;
        final video = _upcomingVideos.removeAt(0);
        if (_playedIds.contains(video.videoId)) continue;
        try {
          final source = await _source(video);
          if (!_isCurrent(request) || !isEnabled) return;
          await _manager.requests.run(request, () async {
            if (!_isCurrent(request) || !isEnabled) return;
            final player = _manager.audioPlayer;
            final resume =
                player.processingState == ProcessingState.completed &&
                player.playing;
            final nextIndex = playlist.length;
            await playlist.add(source);
            if (!_isCurrent(request)) return;
            _playedIds.add(video.videoId);
            _updateUpNext();
            if (resume && player.playing) {
              await player.seek(Duration.zero, index: nextIndex);
              if (_isCurrent(request) && player.playing) _manager.play();
            }
          });
        } catch (error) {
          if (!_isCurrent(request)) return;
          debugPrint('Autoplay candidate unavailable: $error');
        }
      }
    } catch (error) {
      if (_isCurrent(request)) debugPrint('Autoplay unavailable: $error');
    } finally {
      if (_isCurrent(request)) _isFetching = false;
    }
  }

  Future<void> _prefetchRelatedSongs(int request) async {
    final queries = _generateRelatedQueries();
    final results = await ApiService.searchVideos(
      queries[Random().nextInt(queries.length)],
    );
    if (!_isCurrent(request) || !isEnabled) return;
    final queued = _upcomingVideos.map((v) => v.videoId).toSet();
    final fresh =
        results
            .where(
              (v) => !_playedIds.contains(v.videoId) && queued.add(v.videoId),
            )
            .toList();
    fresh.shuffle(Random());
    _upcomingVideos.addAll(fresh.take(8));
  }

  String _buildSeedQuery(VideoResult video) {
    // Extract artist from "Artist - Title" pattern
    final parts = video.title.split(RegExp(r'\s*[-–—|]\s*'));
    if (parts.length >= 2) {
      return parts[0].trim();
    }
    // Fall back to channel name or cleaned title
    if (video.channelTitle.isNotEmpty) {
      return video.channelTitle;
    }
    return _cleanTitle(video.title);
  }

  List<String> _generateRelatedQueries() {
    final queries = <String>[];
    if (_seedQuery.isNotEmpty) {
      queries.add('$_seedQuery songs');
      queries.add('$_seedQuery music');
      queries.add('songs like $_seedQuery');
      queries.add('$_seedQuery mix');
    }
    // Fallback
    if (queries.isEmpty) {
      queries.addAll(['trending music 2026', 'popular songs', 'top hits']);
    }
    return queries;
  }

  static final RegExp _noisePattern = RegExp(
    r'\b(official|video|music|lyrics|audio|hd|hq|4k|1080p|remix|'
    r'feat|ft|featuring|prod|clip|officiel|mv|m\/v|visualizer)\b',
    caseSensitive: false,
  );

  String _cleanTitle(String title) {
    return title
        .replaceAll(_noisePattern, '')
        .replaceAll(RegExp(r'[^\w\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
