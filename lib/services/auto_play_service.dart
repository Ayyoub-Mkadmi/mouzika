import 'package:flutter/foundation.dart';
import '../models/video_result.dart';
import 'playback_coordinator.dart';

/// Compatibility API for existing screens; queue ownership lives in the
/// playback coordinator.
class AutoPlayService {
  AutoPlayService._();
  static final AutoPlayService _instance = AutoPlayService._();
  factory AutoPlayService() => _instance;
  final PlaybackCoordinator _coordinator = PlaybackCoordinator();

  bool get isEnabled => _coordinator.isEnabled;
  set isEnabled(bool value) => _coordinator.isEnabled = value;
  ValueNotifier<String?> get upNextTitle => _coordinator.upNextTitle;
  bool get hasActiveSession => _coordinator.hasActiveSession;
  int get queueLength => _coordinator.queueLength;
  Future<void> startSession(
    VideoResult seedVideo, {
    void Function(double progress)? onProgress,
  }) => _coordinator.startSession(seedVideo, onProgress: onProgress);
  void toggle() => _coordinator.toggle();
  void stopSession() => _coordinator.stopSession();
}
