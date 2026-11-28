import 'dart:async';

/// Serializes native-player mutations and discards superseded selections.
class PlaybackRequests {
  int _generation = 0;
  Future<void> _tail = Future.value();

  int begin() => ++_generation;
  bool isCurrent(int request) => request == _generation;

  Future<bool> run(int request, Future<void> Function() action) async {
    final previous = _tail;
    final finished = Completer<void>();
    _tail = finished.future;
    try {
      await previous;
      if (!isCurrent(request)) return false;
      await action();
      return isCurrent(request);
    } catch (_) {
      if (!isCurrent(request)) return false;
      rethrow;
    } finally {
      // An unsuccessful load must not poison subsequent selections.
      finished.complete();
    }
  }
}
