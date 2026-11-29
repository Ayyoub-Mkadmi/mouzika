import 'package:flutter_test/flutter_test.dart';
import 'package:mouzika/models/video_result.dart';
import 'package:mouzika/services/personal_library.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('likes use video identity and persist a displayable track', () async {
    SharedPreferences.setMockInitialValues({});
    final library = PersonalLibrary.instance;
    final song = VideoResult(
      videoId: 'abcdefghijk',
      title: 'Song',
      thumbnailUrl: 'cover',
      duration: '3:00',
      channelTitle: 'Artist',
    );
    expect(await library.toggleLike(song), true);
    expect(library.isLiked(song.videoId), true);
    expect((await library.likedTracks()).single.title, 'Song');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('liked_tracks_v1'), contains('youtube:abcdefghijk'));
    expect(await library.toggleLike(song), false);
    expect(library.isLiked(song.videoId), false);
  });
}
