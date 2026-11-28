import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mouzika/models/video_result.dart';
import 'package:mouzika/services/stream_loading_state.dart';

void main() {
  testWidgets(
    'pending song changes remain visible while loading stays active',
    (tester) async {
      final loading = StreamLoadingState();
      addTearDown(loading.stopLoading);
      VideoResult song(String title) => VideoResult(
        videoId: title,
        title: title,
        thumbnailUrl: '',
        duration: '03:00',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ListenableBuilder(
            listenable: loading,
            builder: (context, _) => Text(loading.video?.title ?? 'idle'),
          ),
        ),
      );
      loading.startLoading(song('First song'));
      await tester.pump();
      expect(find.text('First song'), findsOneWidget);
      loading.startLoading(song('Latest song'));
      await tester.pump();
      expect(find.text('Latest song'), findsOneWidget);
      expect(find.text('First song'), findsNothing);
      loading.stopLoading();
      await tester.pump();
      expect(find.text('idle'), findsOneWidget);
    },
  );
}
