import 'dart:convert';
import '../backend/youtube_service.dart';
import '../models/video_result.dart';

/// A single query owns its client and pagination cursor until disposed.
class SearchSession {
  SearchSession({YouTubeService? service})
    : _service = service ?? YouTubeService();

  final YouTubeService _service;
  bool _disposed = false;
  bool _started = false;
  Future<List<VideoResult>>? _pendingPage;

  bool get hasMoreResults => !_disposed && _service.hasMoreResults;

  Future<List<VideoResult>> search(String query) async {
    if (_disposed || _started) throw StateError('Create a session per query');
    _started = true;
    final json = await _service.searchVideos(query);
    return _disposed ? [] : _decode(json);
  }

  Future<List<VideoResult>> loadMore() {
    if (!hasMoreResults) return Future.value([]);
    return _pendingPage ??= _loadMore();
  }

  Future<List<VideoResult>> _loadMore() async {
    try {
      final json = await _service.loadMoreResults();
      return _disposed || json == null ? [] : _decode(json);
    } finally {
      _pendingPage = null;
    }
  }

  static List<VideoResult> _decode(String json) {
    final data = jsonDecode(json) as Map<String, dynamic>;
    return (data['results'] as List)
        .map((item) => VideoResult.fromJson(item))
        .toList();
  }

  void dispose() {
    _disposed = true;
    _service.dispose();
  }
}

class ApiService {
  /// Background discovery never shares a cursor with foreground search.
  static Future<List<VideoResult>> searchVideos(String query) async {
    final session = SearchSession();
    try {
      return await session.search(query);
    } finally {
      session.dispose();
    }
  }
}
