import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/video_result.dart';
import '../models/playback_source.dart';
import 'api_service.dart';
import 'audio_player_manager.dart';
import 'stream_resolver.dart';
import 'listening_history.dart';
import 'stream_loading_state.dart';
import 'audio_storage_manager.dart';

/// Bounded autoplay queue owned by the current playback selection.
class PlaybackCoordinator {
  static final PlaybackCoordinator _instance = PlaybackCoordinator._internal();
  factory PlaybackCoordinator() => _instance;
  PlaybackCoordinator._internal() {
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
  bool _automaticAllowed = true;
  final ValueNotifier<String?> upNextTitle = ValueNotifier(null);
  final ValueNotifier<List<QueueEntry>> queue = ValueNotifier(const []);
  final ValueNotifier<List<QueueEntry>> restorableQueue = ValueNotifier(
    const [],
  );
  final ValueNotifier<int> currentIndex = ValueNotifier(0);
  final ValueNotifier<LoopMode> repeatMode = ValueNotifier(LoopMode.off);
  final ValueNotifier<bool> shuffleEnabled = ValueNotifier(false);
  final ValueNotifier<String?> playbackError = ValueNotifier(null);
  final List<QueueEntry> _entries = [];
  Future<void> _persistenceTail = Future.value();
  int _entrySequence = 0;
  StreamSubscription<int?>? _indexSub;
  StreamSubscription<ProcessingState>? _stateSub;
  StreamSubscription<PlayerException>? _errorSub;
  static const int _queueAhead = 2;

  bool _isCurrent(int request) =>
      _request == request && _manager.requests.isCurrent(request);

  Future<void> startSession(
    VideoResult seedVideo, {
    void Function(double progress)? onProgress,
  }) async {
    final request = _manager.beginSelection();
    restorableQueue.value = const [];
    _request = request;
    _automaticAllowed = true;
    playbackError.value = null;
    _playedIds.add(seedVideo.videoId);
    _entries
      ..clear()
      ..add(_entry(PlaybackSource.remote(seedVideo)));
    _publishQueue();
    _seedQuery = _buildSeedQuery(seedVideo);
    final loading = StreamLoadingState();
    loading.startLoading(seedVideo);
    try {
      final source = _source(PlaybackSource.remote(seedVideo));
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

  /// Local files use the same queue and native player as remote entries.
  Future<void> startFiles(List<File> files, {int initialIndex = 0}) async {
    if (files.isEmpty || initialIndex < 0 || initialIndex >= files.length) {
      throw ArgumentError('Playlist must contain the selected track');
    }
    final request = _manager.beginSelection();
    _request = request;
    _automaticAllowed = false;
    playbackError.value = null;
    final sources = await Future.wait(files.map(PlaybackSource.fromFile));
    if (!_isCurrent(request)) return;
    final playlist = ConcatenatingAudioSource(
      children: sources.map(_source).toList(),
    );
    _playlist = playlist;
    _entries
      ..clear()
      ..addAll(sources.map(_entry));
    currentIndex.value = initialIndex;
    _publishQueue();
    final loaded = await _manager.setStreamPlaylist(
      playlist,
      request: request,
      initialIndex: initialIndex,
    );
    if (!loaded || !_isCurrent(request)) return;
    _manager.play();
    _setupListeners(request);
    _updateUpNext();
  }

  AudioSource _source(PlaybackSource source) => StreamResolver.deferredSource(
    source,
    tag: MediaItem(
      id:
          source.id.value.startsWith('youtube:')
              ? source.video.videoId
              : source.id.value,
      title: source.video.title,
      artUri: Uri.tryParse(source.video.thumbnailUrl),
      artist:
          source.video.channelTitle.isEmpty
              ? 'Unknown Artist'
              : source.video.channelTitle,
      extras: {'trackId': source.id.value},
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
    _errorSub?.cancel();
    _indexSub = null;
    _stateSub = null;
    _errorSub = null;
    _playlist = null;
    _automaticAllowed = false;
    _entries.clear();
    _publishQueue();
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
    currentIndex.value = index ?? 0;
    _publishQueue();
  }

  void _setupListeners(int request) {
    _errorSub = _manager.audioPlayer.errorStream.listen((error) {
      if (!_isCurrent(request)) return;
      final index = error.index ?? _manager.audioPlayer.currentIndex ?? 0;
      if (index >= 0 && index < _entries.length) {
        StreamResolver.invalidate(_entries[index].video.videoId);
        playbackError.value =
            'Could not play ${_entries[index].video.title}. Retry or skip.';
      } else {
        playbackError.value = 'Playback failed. Retry or skip.';
      }
    });
    _indexSub = _manager.audioPlayer.currentIndexStream.listen((_) {
      if (!_isCurrent(request)) return;
      _updateUpNext();
      if (isEnabled && _automaticAllowed) unawaited(_enqueueNextSongs(request));
    });
    _stateSub = _manager.audioPlayer.processingStateStream.listen((state) {
      if (_isCurrent(request) &&
          state == ProcessingState.completed &&
          isEnabled &&
          _automaticAllowed) {
        unawaited(_enqueueNextSongs(request));
      }
    });
  }

  Future<void> _enqueueNextSongs(int request) async {
    final playlist = _playlist;
    if (!_isCurrent(request) ||
        !isEnabled ||
        !_automaticAllowed ||
        _isFetching ||
        playlist == null) {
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
          final source = _source(PlaybackSource.remote(video));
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
            _entries.add(_entry(PlaybackSource.remote(video), automatic: true));
            _publishQueue();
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

  QueueEntry _entry(
    PlaybackSource source, {
    bool automatic = false,
    bool priorityNext = false,
  }) => QueueEntry(
    '${DateTime.now().microsecondsSinceEpoch}-${_entrySequence++}',
    source.video,
    source: source,
    automatic: automatic,
    priorityNext: priorityNext,
  );

  void _publishQueue() {
    queue.value = List.unmodifiable(_entries);
    final index = currentIndex.value;
    final protected = <String>{};
    for (var i = index; i < _entries.length && i <= index + 1; i++) {
      final id = _entries[i].source.id;
      if (id.value.startsWith('youtube:')) {
        protected.add(_entries[i].source.video.videoId);
      }
    }
    unawaited(
      AudioStorageManager.instance.then(
        (storage) => storage.setProtectedIds(protected),
      ),
    );
    final snapshot = jsonEncode({
      'index': currentIndex.value,
      'entries': [for (final entry in _entries) entry.toJson()],
    });
    _persistenceTail = _persistenceTail
        .then((_) async {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('playback_queue_v1', snapshot);
        })
        .catchError((Object error) {
          debugPrint('Could not save queue: $error');
        });
  }

  /// Restore metadata only. Playback resumes after an explicit user action.
  Future<void> restoreQueue() async {
    if (_playlist != null) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('playback_queue_v1');
    if (raw == null) return;
    try {
      final data = Map<String, dynamic>.from(jsonDecode(raw));
      final entries =
          (data['entries'] as List)
              .map(
                (item) => QueueEntry.fromJson(Map<String, dynamic>.from(item)),
              )
              .toList();
      final index = (data['index'] as num?)?.toInt() ?? 0;
      if (index >= 0 && index < entries.length) {
        restorableQueue.value = List.unmodifiable(entries.skip(index));
      }
    } catch (error) {
      debugPrint('Could not restore queue metadata: $error');
    }
  }

  Future<void> resumeRestoredQueue() async {
    final saved = List<QueueEntry>.from(restorableQueue.value);
    if (saved.isEmpty) return;
    try {
      await startSource(saved.first.source);
    } catch (_) {
      restorableQueue.value = List.unmodifiable(saved);
      rethrow;
    }
    for (final entry in saved.skip(1)) {
      try {
        await enqueueSource(entry.source);
      } catch (error) {
        debugPrint('Saved queue item unavailable: $error');
      }
    }
  }

  /// Manual entries go before suggestions. Repeated Play Next is FIFO.
  Future<void> enqueue(VideoResult video, {bool playNext = false}) async {
    await enqueueSource(PlaybackSource.remote(video), playNext: playNext);
  }

  Future<void> startSource(PlaybackSource source) async {
    if (source.id.value.startsWith('youtube:')) {
      await startSession(source.video);
    } else if (source.localPath != null) {
      await startFiles([File(source.localPath!)]);
    } else {
      throw StateError('Track has no available source');
    }
  }

  Future<void> enqueueSource(
    PlaybackSource source, {
    bool playNext = false,
  }) async {
    final request = _request;
    final playlist = _playlist;
    if (request == null || playlist == null || !_isCurrent(request)) {
      await startSource(source);
      return;
    }
    final audioSource = _source(source);
    if (!_isCurrent(request)) return;
    await _manager.requests.run(request, () async {
      if (!_isCurrent(request)) return;
      final current = _manager.audioPlayer.currentIndex ?? 0;
      final index = QueueOrder.insertionIndex(
        _entries,
        current,
        playNext: playNext,
      );
      await playlist.insert(index, audioSource);
      _entries.insert(index, _entry(source, priorityNext: playNext));
      _publishQueue();
      _updateUpNext();
    });
  }

  Future<void> remove(String entryId) async {
    final request = _request;
    final playlist = _playlist;
    if (request == null || playlist == null) return;
    await _manager.requests.run(request, () async {
      final index = _entries.indexWhere((entry) => entry.id == entryId);
      if (index < 0) return;
      final current = _manager.audioPlayer.currentIndex ?? 0;
      if (index == current && _entries.length == 1) {
        await _manager.audioPlayer.stop();
      }
      await playlist.removeAt(index);
      _entries.removeAt(index);
      _publishQueue();
      _updateUpNext();
    });
  }

  Future<void> reorder(String entryId, int destination) async {
    final request = _request;
    final playlist = _playlist;
    if (request == null || playlist == null) return;
    await _manager.requests.run(request, () async {
      final from = _entries.indexWhere((entry) => entry.id == entryId);
      final current = _manager.audioPlayer.currentIndex ?? 0;
      if (from <= current ||
          destination <= current ||
          destination >= _entries.length)
        return;
      await playlist.move(from, destination);
      final entry = _entries.removeAt(from);
      _entries.insert(destination, entry);
      _publishQueue();
      _updateUpNext();
    });
  }

  Future<void> next() => _manager.audioPlayer.seekToNext();
  Future<void> previous() => _manager.audioPlayer.seekToPrevious();
  Future<void> skipFailed() async {
    final index = _manager.audioPlayer.currentIndex ?? 0;
    if (index + 1 < _entries.length) {
      await _manager.audioPlayer.seek(Duration.zero, index: index + 1);
      _manager.play();
    } else {
      await _manager.audioPlayer.stop();
    }
    playbackError.value = null;
  }

  void play() => _manager.play();
  void pause() => _manager.pause();

  Future<void> retryCurrent() async {
    final index = _manager.audioPlayer.currentIndex ?? 0;
    if (index < 0 || index >= _entries.length) return;
    final request = _request;
    final playlist = _playlist;
    if (request == null || playlist == null) return;
    final source = _entries[index].source;
    if (source.id.value.startsWith('youtube:')) {
      StreamResolver.invalidate(source.video.videoId);
    }
    final replacement = _source(source);
    if (!_isCurrent(request)) return;
    await _manager.requests.run(request, () async {
      await playlist.removeAt(index);
      await playlist.insert(index, replacement);
      await _manager.audioPlayer.seek(Duration.zero, index: index);
      _manager.play();
      playbackError.value = null;
    });
  }

  Future<void> cycleRepeat() async {
    final next = switch (repeatMode.value) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    };
    await _manager.audioPlayer.setLoopMode(next);
    repeatMode.value = next;
  }

  Future<void> toggleShuffle() async {
    final enabled = !shuffleEnabled.value;
    if (enabled) await _manager.audioPlayer.shuffle();
    await _manager.audioPlayer.setShuffleModeEnabled(enabled);
    shuffleEnabled.value = enabled;
  }
}

class QueueEntry {
  QueueEntry(
    this.id,
    this.video, {
    PlaybackSource? source,
    this.automatic = false,
    this.priorityNext = false,
  }) : source = source ?? PlaybackSource.remote(video);
  final String id;
  final VideoResult video;
  final PlaybackSource source;
  final bool automatic;
  final bool priorityNext;

  Map<String, dynamic> toJson() => {
    'id': id,
    'video': video.toJson(),
    'source': source.toJson(),
    'automatic': automatic,
    'priorityNext': priorityNext,
  };

  factory QueueEntry.fromJson(Map<String, dynamic> json) => QueueEntry(
    json['id'] as String,
    VideoResult.fromJson(Map<String, dynamic>.from(json['video'])),
    source:
        json['source'] == null
            ? null
            : PlaybackSource.fromJson(
              Map<String, dynamic>.from(json['source']),
            ),
    automatic: json['automatic'] == true,
    priorityNext: json['priorityNext'] == true,
  );
}

class QueueOrder {
  static int insertionIndex(
    List<QueueEntry> entries,
    int current, {
    required bool playNext,
  }) {
    final firstAutomatic = entries.indexWhere(
      (entry) => entry.automatic,
      current + 1,
    );
    final boundary = firstAutomatic < 0 ? entries.length : firstAutomatic;
    if (!playNext) return boundary;
    var index = current + 1;
    while (index < boundary && entries[index].priorityNext) index++;
    return index.clamp(0, boundary);
  }
}
