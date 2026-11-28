import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:mouzika/models/playlist.dart';
import 'package:mouzika/models/track.dart';
import 'package:mouzika/models/video_result.dart';
import 'package:mouzika/services/api_service.dart';
import 'package:mouzika/services/auto_play_service.dart';
import 'package:mouzika/services/downloader.dart';
import 'package:mouzika/services/recommendation_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/search_bar_widget.dart';
import '../widgets/search_result_item.dart';
import '../widgets/recently_played_section.dart';
import '../widgets/playlists_section.dart';
import '../widgets/search_state_widgets.dart';
import '../widgets/recommendations_section.dart';
import 'api_key_settings_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen>
    with AutomaticKeepAliveClientMixin, SingleTickerProviderStateMixin {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  List<VideoResult> _results = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  String? _error;
  bool _isSearchMode = false;
  List<Track> _tracks = [];
  List<Track> _recentlyPlayedTracks = [];
  List<Playlist> _playlists = [];
  late Box<Track> trackBox;
  late Box<String> recentlyPlayedBox;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  SearchSession? _searchSession;
  int _searchGeneration = 0;
  int _playGeneration = 0;
  String? _pageError;
  String? _streamingVideoId; // ID of the song currently being stream-loaded

  Timer? _debounceTimer;

  /// Download progress tracking: videoId → progress (0.0–1.0)
  final Map<String, double> _downloadProgress = {};
  final Set<String> _downloadedIds = {};

  final ScrollController _scrollController = ScrollController();

  final GlobalKey<RecommendationsSectionState> _recommendationsKey =
      GlobalKey<RecommendationsSectionState>();

  // Hidden access gesture
  int _tapCount = 0;
  DateTime? _lastTapTime;
  final Duration _tapInterval = const Duration(milliseconds: 400);

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _initHive();
    _loadPlaylists();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _animationController.forward();
    _scrollController.addListener(_onScroll);
  }

  Future<void> _initHive() async {
    trackBox = Hive.box<Track>('tracks');
    if (!Hive.isBoxOpen('recently_played')) {
      recentlyPlayedBox = await Hive.openBox<String>('recently_played');
    } else {
      recentlyPlayedBox = Hive.box<String>('recently_played');
    }
    _loadTracks();
    _loadRecentlyPlayed();
    _loadDownloadedIds();
  }

  void _loadDownloadedIds() {
    _downloadedIds.clear();
    for (final track in trackBox.values) {
      _downloadedIds.add(track.videoId);
    }
  }

  Future<void> _loadTracks() async {
    if (!mounted) return;
    setState(() {
      _tracks =
          trackBox.values.where((track) {
            final file = File(track.mp3Path);
            return file.existsSync();
          }).toList();
    });
    _loadDownloadedIds();
  }

  Future<void> _loadRecentlyPlayed() async {
    if (!mounted) return;
    final recentIds = recentlyPlayedBox.values.toList();
    final currentTracks = List<Track>.from(_tracks);
    if (recentIds.isEmpty) {
      setState(() => _recentlyPlayedTracks = currentTracks);
      return;
    }
    final sortedTracks = <Track>[];
    final addedIds = <String>{};
    for (final id in recentIds.reversed) {
      final matches = currentTracks.where((t) => t.videoId == id);
      if (matches.isNotEmpty && addedIds.add(matches.first.videoId)) {
        sortedTracks.add(matches.first);
      }
    }
    for (final track in currentTracks) {
      if (addedIds.add(track.videoId)) {
        sortedTracks.add(track);
      }
    }
    setState(() => _recentlyPlayedTracks = sortedTracks);
  }

  Future<void> _loadPlaylists() async {
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final playlistData = prefs.getStringList('playlists') ?? [];
    setState(() {
      _playlists =
          playlistData.map((e) => Playlist.fromJson(json.decode(e))).toList();
    });
  }

  Future<void> _savePlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    final playlistData =
        _playlists.map((p) => json.encode(p.toJson())).toList();
    await prefs.setStringList('playlists', playlistData);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchSession?.dispose();
    _searchGeneration++;
    _scrollController.dispose();
    _animationController.dispose();
    _controller.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _invalidateSearch() {
    _searchGeneration++;
    _searchSession?.dispose();
    _searchSession = null;
  }

  void _onScroll() {
    if (!_isSearchMode || _isLoadingMore || _isLoading || _pageError != null)
      return;
    if (!(_searchSession?.hasMoreResults ?? false)) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMoreResults();
    }
  }

  Future<void> _loadMoreResults() async {
    final session = _searchSession;
    final generation = _searchGeneration;
    if (!mounted ||
        _isLoadingMore ||
        session == null ||
        !session.hasMoreResults)
      return;
    setState(() {
      _isLoadingMore = true;
      _pageError = null;
    });
    try {
      final moreResults = await session.loadMore();
      if (!mounted || generation != _searchGeneration) return;
      final ids = _results.map((v) => v.videoId).toSet();
      setState(
        () => _results.addAll(moreResults.where((v) => ids.add(v.videoId))),
      );
    } catch (_) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() => _pageError = 'Could not load more songs. Tap to retry.');
    } finally {
      if (mounted && generation == _searchGeneration) {
        setState(() => _isLoadingMore = false);
      }
    }
  }

  Future<void> _searchVideos(String query) async {
    _debounceTimer?.cancel();
    _invalidateSearch();
    if (!mounted) return;
    final generation = _searchGeneration;
    final normalized = query.trim();
    setState(() {
      _isSearchMode = normalized.isNotEmpty;
      _isLoading = normalized.isNotEmpty;
      _isLoadingMore = false;
      _pageError = null;
      _error = null;
      _results = [];
    });
    if (normalized.isEmpty) return;
    final session = SearchSession();
    _searchSession = session;
    try {
      final results = await session.search(normalized);
      if (!mounted || generation != _searchGeneration) return;
      final ids = <String>{};
      setState(
        () => _results = results.where((v) => ids.add(v.videoId)).toList(),
      );
      _animationController.forward(from: 0);
      unawaited(RecommendationService().recordSearch(normalized));
    } catch (_) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() => _error = 'Failed to fetch results. Please try again.');
    } finally {
      if (mounted && generation == _searchGeneration) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _onSearchChanged(String value) {
    _debounceTimer?.cancel();
    // Invalidate immediately, including during the debounce and when cleared.
    _invalidateSearch();
    setState(() {
      _isLoading = false;
      _isLoadingMore = false;
      _pageError = null;
      _error = null;
      if (value.trim().isEmpty) {
        _isSearchMode = false;
        _results = [];
      }
    });
    if (value.trim().length >= 3) {
      _debounceTimer = Timer(
        const Duration(milliseconds: 350),
        () => _searchVideos(value),
      );
    }
  }

  void _onTrackPlayed(Track track) {
    recentlyPlayedBox.add(track.videoId);
    if (recentlyPlayedBox.length > 50) {
      recentlyPlayedBox.deleteAt(0);
    }
    _loadRecentlyPlayed();
  }

  /// Download a video — with progress tracking.
  void _onDownloadVideo(VideoResult video) async {
    if (_downloadProgress.containsKey(video.videoId)) return;
    if (_downloadedIds.contains(video.videoId)) return;

    if (!mounted) return;
    setState(() => _downloadProgress[video.videoId] = 0.0);

    final ok = await Downloader.downloadAndStore(
      video,
      onProgress: (progress) {
        if (!mounted) return;
        if (progress < 0) {
          setState(() => _downloadProgress.remove(video.videoId));
          return;
        }
        setState(() => _downloadProgress[video.videoId] = progress);
      },
    );

    if (!mounted) return;
    setState(() {
      _downloadProgress.remove(video.videoId);
      if (ok) _downloadedIds.add(video.videoId);
    });

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? '✓ Saved "${video.title}"' : '✗ Download failed – try again',
          style: GoogleFonts.poppins(fontSize: 13),
        ),
        backgroundColor: ok ? Colors.green[700] : Colors.red[700],
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
    _loadTracks();
    _loadRecentlyPlayed();

    if (ok) {
      RecommendationService().invalidateCache();
      _recommendationsKey.currentState?.refresh();
    }
  }

  /// Play a video stream — uses StreamResolver + AutoPlay.
  /// Loading state is shown in the mini player via StreamLoadingState.
  Future<void> _onPlayVideo(VideoResult video) async {
    if (!mounted) return;
    final generation = ++_playGeneration;
    setState(() => _streamingVideoId = video.videoId);
    try {
      await AutoPlayService().startSession(video);
    } catch (_) {
      if (mounted && generation == _playGeneration) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Could not play this song. Please try again.'),
            action: SnackBarAction(
              label: 'Retry',
              onPressed: () => _onPlayVideo(video),
            ),
          ),
        );
      }
    } finally {
      if (mounted && generation == _playGeneration) {
        setState(() => _streamingVideoId = null);
      }
    }
  }

  Widget _buildSearchResults() {
    if (_isLoading) {
      return SearchStateWidgets.buildLoadingState(context);
    } else if (_error != null) {
      return SearchStateWidgets.buildErrorState(
        context,
        _error!,
        () => _searchVideos(_controller.text),
      );
    } else if (_results.isEmpty) {
      return SearchStateWidgets.buildEmptyState(context, _fadeAnimation, () {
        if (!mounted) return;
        _invalidateSearch();
        setState(() {
          _isSearchMode = false;
          _controller.clear();
        });
        FocusScope.of(context).unfocus();
      });
    }
    return AnimationLimiter(
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.only(top: 8, bottom: 80),
        itemCount:
            _results.length + (_isLoadingMore || _pageError != null ? 1 : 0),
        physics: const BouncingScrollPhysics(),
        itemBuilder: (context, index) {
          // Loading spinner at the bottom during infinite scroll
          if (index == _results.length) {
            if (_pageError != null) {
              return TextButton(
                onPressed: _loadMoreResults,
                child: Text(_pageError!),
              );
            }
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).primaryColor,
                  ),
                ),
              ),
            );
          }

          final video = _results[index];
          return SearchResultItem(
            video: video,
            index: index,
            onDownload: _onDownloadVideo,
            onPlay: _onPlayVideo,
            isDownloading: _downloadProgress.containsKey(video.videoId),
            isDownloaded: _downloadedIds.contains(video.videoId),
            isStreamLoading: _streamingVideoId == video.videoId,
            downloadProgress: _downloadProgress[video.videoId] ?? 0.0,
          );
        },
      ),
    );
  }

  Widget _buildHomeContent() {
    final bool hasContent = _tracks.isNotEmpty || _playlists.isNotEmpty;
    if (!hasContent) {
      return SearchStateWidgets.buildWelcomeState(context, () {
        _searchFocus.requestFocus();
        _controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _controller.text.length,
        );
      });
    }
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RecentlyPlayedSection(
            tracks: _recentlyPlayedTracks,
            onRefreshTracks: () {
              _loadTracks();
              _loadRecentlyPlayed();
            },
          ),
          RecommendationsSection(
            key: _recommendationsKey,
            onPlay: _onPlayVideo,
            onDownload: _onDownloadVideo,
          ),
          PlaylistsSection(
            playlists: _playlists,
            tracks: _tracks,
            onRefreshPlaylists: _loadPlaylists,
          ),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  void _handleTap() {
    final now = DateTime.now();
    if (_lastTapTime == null || now.difference(_lastTapTime!) > _tapInterval) {
      _tapCount = 1;
    } else {
      _tapCount++;
    }
    _lastTapTime = now;

    if (_tapCount >= 4) {
      _tapCount = 0;
      _lastTapTime = null;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const ApiKeySettingsScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return GestureDetector(
      onTap: _handleTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          SearchBarWidget(
            controller: _controller,
            focusNode: _searchFocus,
            onSubmitted: _searchVideos,
            onChanged: _onSearchChanged,
            onSearchPressed: () => _searchVideos(_controller.text),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child:
                  _isSearchMode ? _buildSearchResults() : _buildHomeContent(),
            ),
          ),
        ],
      ),
    );
  }
}
