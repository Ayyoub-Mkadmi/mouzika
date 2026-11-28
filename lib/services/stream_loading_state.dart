import 'package:flutter/foundation.dart';
import '../models/video_result.dart';

/// Global singleton that tracks whether a stream is being loaded.
/// Both SearchScreen (producer) and MiniPlayerWidget (consumer) access this.
class StreamLoadingState extends ChangeNotifier {
  static final StreamLoadingState _instance = StreamLoadingState._internal();
  factory StreamLoadingState() => _instance;
  StreamLoadingState._internal();

  /// Whether a stream is currently being loaded.
  final ValueNotifier<bool> isLoading = ValueNotifier(false);

  /// The video being loaded (for display in mini player).
  VideoResult? video;

  /// Live download progress 0.0–1.0.
  final ValueNotifier<double> progress = ValueNotifier(0.0);

  /// Start loading a new stream.
  void startLoading(VideoResult v) {
    video = v;
    progress.value = 0.0;
    isLoading.value = true;
    notifyListeners();
  }

  /// Update progress.
  void updateProgress(double pct) {
    progress.value = pct;
  }

  /// Clear loading state.
  void stopLoading() {
    isLoading.value = false;
    progress.value = 0.0;
    video = null;
    notifyListeners();
  }
}
