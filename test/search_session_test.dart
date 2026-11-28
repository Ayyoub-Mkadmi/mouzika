import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:mouzika/backend/youtube_service.dart';
import 'package:mouzika/services/api_service.dart';

String results(String id) => jsonEncode({
  'results': [
    {
      'videoId': id,
      'title': id,
      'thumbnail': '',
      'duration': '03:00',
      'channelTitle': 'Artist',
    },
  ],
});

class FakeSearch extends YouTubeService {
  final first = Completer<String>();
  final page = Completer<String?>();
  bool closed = false;
  int pageCalls = 0;
  @override
  Future<String> searchVideos(String query) => first.future;
  @override
  bool get hasMoreResults => true;
  @override
  Future<String?> loadMoreResults() {
    pageCalls++;
    return page.future;
  }

  @override
  void dispose() {
    closed = true;
  }
}

void main() {
  test('background queries cannot replace foreground pagination', () async {
    final foreground = FakeSearch();
    final background = FakeSearch();
    final search = SearchSession(service: foreground);
    final discovery = SearchSession(service: background);
    final first = search.search('jazz');
    final other = discovery.search('rock');
    background.first.complete(results('rock'));
    foreground.first.complete(results('jazz'));
    expect((await first).single.videoId, 'jazz');
    expect((await other).single.videoId, 'rock');
    final next = search.loadMore();
    foreground.page.complete(results('jazz-page-2'));
    expect((await next).single.videoId, 'jazz-page-2');
    expect(background.pageCalls, 0);
    search.dispose();
    discovery.dispose();
  });

  test(
    'clearing a query discards its late results and closes its client',
    () async {
      final service = FakeSearch();
      final session = SearchSession(service: service);
      final pending = session.search('old query');
      session.dispose();
      service.first.complete(results('old'));
      expect(await pending, isEmpty);
      expect(service.closed, isTrue);
      expect(session.hasMoreResults, isFalse);
    },
  );

  test(
    'pagination coalesces duplicate requests and discards late pages',
    () async {
      final service = FakeSearch();
      final session = SearchSession(service: service);
      final search = session.search('query');
      service.first.complete(results('first'));
      await search;
      final a = session.loadMore();
      final b = session.loadMore();
      expect(service.pageCalls, 1);
      session.dispose();
      service.page.complete(results('late'));
      expect(await a, isEmpty);
      expect(await b, isEmpty);
    },
  );

  test('pagination errors are not reported as end of results', () async {
    final service = FakeSearch();
    final session = SearchSession(service: service);
    final search = session.search('query');
    service.first.complete(results('first'));
    await search;
    final page = session.loadMore();
    final expectation = expectLater(page, throwsStateError);
    service.page.completeError(StateError('network unavailable'));
    await expectation;
    expect(session.hasMoreResults, isTrue);
    session.dispose();
  });
}
