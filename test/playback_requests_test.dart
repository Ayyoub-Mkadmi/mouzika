import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mouzika/services/playback_requests.dart';

void main() {
  test(
    'a superseded load failure does not surface over the new selection',
    () async {
      final requests = PlaybackRequests();
      final started = Completer<void>();
      final release = Completer<void>();
      final pending = requests.run(requests.begin(), () async {
        started.complete();
        await release.future;
        throw StateError('Old source failed');
      });
      await started.future;
      final current = requests.begin();
      release.complete();
      expect(await pending, isFalse);
      expect(await requests.run(current, () async {}), isTrue);
    },
  );

  test(
    'rapid selections serialize loads and only the latest can play',
    () async {
      final requests = PlaybackRequests();
      final started = Completer<void>();
      final release = Completer<void>();
      final events = <String>[];
      final a = requests.begin();
      final first = requests.run(a, () async {
        events.add('load A');
        started.complete();
        await release.future;
        if (requests.isCurrent(a)) events.add('play A');
      });
      await started.future;
      final b = requests.begin();
      final second = requests.run(b, () async => events.add('load B'));
      final c = requests.begin();
      final third = requests.run(c, () async => events.add('play C'));
      release.complete();
      expect(await first, isFalse);
      expect(await second, isFalse);
      expect(await third, isTrue);
      expect(events, ['load A', 'play C']);
    },
  );

  test('a failed source does not prevent the next selection loading', () async {
    final requests = PlaybackRequests();
    await expectLater(
      requests.run(requests.begin(), () async {
        throw StateError('Unavailable source');
      }),
      throwsStateError,
    );
    var loaded = false;
    expect(
      await requests.run(requests.begin(), () async {
        loaded = true;
      }),
      isTrue,
    );
    expect(loaded, isTrue);
  });

  test(
    'a new selection invalidates a pending resolver before player mutation',
    () async {
      final requests = PlaybackRequests();
      final old = requests.begin();
      requests.begin();
      var changedSource = false;
      expect(
        await requests.run(old, () async {
          changedSource = true;
        }),
        isFalse,
      );
      expect(changedSource, isFalse);
    },
  );
}
