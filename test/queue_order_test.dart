import 'package:flutter_test/flutter_test.dart';
import 'package:mouzika/models/video_result.dart';
import 'package:mouzika/models/track_id.dart';
import 'package:mouzika/models/playback_source.dart';
import 'package:mouzika/services/playback_coordinator.dart';

void main() {
  final song = VideoResult(
    videoId: 'abcdefghijk',
    title: 'Song',
    thumbnailUrl: '',
    duration: '',
  );
  test('manual entries precede suggestions and repeated play-next is FIFO', () {
    final entries = [
      QueueEntry('current', song),
      QueueEntry('manual', song, priorityNext: true),
      QueueEntry('auto', song, automatic: true),
    ];
    expect(QueueOrder.insertionIndex(entries, 0, playNext: true), 2);
    expect(QueueOrder.insertionIndex(entries, 0, playNext: false), 2);
    entries.insert(2, QueueEntry('second-next', song, priorityNext: true));
    expect(QueueOrder.insertionIndex(entries, 0, playNext: true), 3);
    final restored = QueueEntry.fromJson(entries[2].toJson());
    expect(restored.id, 'second-next');
    expect(restored.video.videoId, song.videoId);
    expect(restored.priorityNext, true);
  });

  test('mixed local and remote entries retain independent identities', () {
    final local = PlaybackSource(
      id: TrackId.local('durable-1'),
      localPath: '/music/import.m4a',
      video: VideoResult(
        videoId: 'local:durable-1',
        title: 'Imported song',
        thumbnailUrl: '',
        duration: '',
      ),
    );
    final entries = [
      QueueEntry('one', song),
      QueueEntry('two', local.video, source: local),
      QueueEntry('three', song),
    ];
    expect(entries.map((entry) => entry.id).toSet().length, 3);
    expect(QueueEntry.fromJson(entries[1].toJson()).source.id, local.id);
    expect(
      QueueEntry.fromJson(entries[1].toJson()).source.localPath,
      '/music/import.m4a',
    );
    expect(entries[0].source.id, entries[2].source.id);
  });
}
