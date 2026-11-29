import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mouzika/models/playback_source.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('untracked local file keeps its generated identity', () async {
    SharedPreferences.setMockInitialValues({});
    final dir = await Directory.systemTemp.createTemp('mouzika-local-id-');
    final file = File('${dir.path}/song.m4a');
    await file.writeAsBytes([1, 2, 3]);
    final first = await PlaybackSource.fromFile(file);
    final second = await PlaybackSource.fromFile(file);
    expect(first.id, second.id);
    expect(first.id.value, startsWith('local:'));
    expect(PlaybackSource.fromJson(first.toJson()).id, first.id);
    await dir.delete(recursive: true);
  });
}
