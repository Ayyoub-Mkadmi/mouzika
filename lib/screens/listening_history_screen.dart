import 'package:flutter/material.dart';
import '../models/video_result.dart';
import '../services/listening_history.dart';
import '../services/auto_play_service.dart';
import '../services/personal_library.dart';
import '../theme/mouzika_tokens.dart';
import '../widgets/design_system/mouzika_section_heading.dart';
import '../widgets/design_system/track_artwork.dart';

class ListeningHistoryScreen extends StatefulWidget {
  const ListeningHistoryScreen({super.key});
  @override
  State<ListeningHistoryScreen> createState() => _ListeningHistoryScreenState();
}

class _ListeningHistoryScreenState extends State<ListeningHistoryScreen> {
  final history = ListeningHistory.instance;
  List<VideoResult> songs = [];
  final Set<String> offline = {};
  String? loading;
  String? error;
  @override
  void initState() {
    super.initState();
    history.revision.addListener(_refresh);
    _refresh();
  }

  @override
  void dispose() {
    history.revision.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refresh() async {
    final entries = await history.entries();
    final available = <String>{};
    for (final song in entries.take(ListeningHistory.maxOfflineSongs)) {
      if (await history.offlineFile(song.videoId) != null)
        available.add(song.videoId);
    }
    if (mounted)
      setState(() {
        songs = entries;
        offline
          ..clear()
          ..addAll(available);
      });
  }

  Future<void> _play(VideoResult song) async {
    setState(() {
      loading = song.videoId;
      error = null;
    });
    try {
      await AutoPlayService().startSession(song);
    } catch (_) {
      if (mounted)
        setState(() => error = 'This song is unavailable. Connect and retry.');
    } finally {
      if (mounted) setState(() => loading = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      children: [
        const MouzikaSectionHeading(title: 'Listening history'),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Your recent plays. The newest 10 can be kept for offline listening within a 500 MB cache.',
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(error!, style: TextStyle(color: colors.error)),
          ),
        if (songs.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Songs you play will appear here.'),
          ),
        for (var index = 0; index < songs.length; index++)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 20, 0),
            child: Container(
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border.all(
                  color: colors.onSurface,
                  width: MouzikaTokens.border,
                ),
                boxShadow: [
                  BoxShadow(
                    color: colors.onSurface,
                    offset: const Offset(
                      MouzikaTokens.shadowOffset,
                      MouzikaTokens.shadowOffset,
                    ),
                  ),
                ],
              ),
              child: ListTile(
                onTap: () => _play(songs[index]),
                leading: TrackArtwork(
                  networkUrl:
                      songs[index].thumbnailUrl.isNotEmpty
                          ? songs[index].thumbnailUrl
                          : 'https://i.ytimg.com/vi/${songs[index].videoId}/mqdefault.jpg',
                  size: 48,
                  useCachedNetworkImage: true,
                ),
                title: Text(
                  songs[index].title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  index < ListeningHistory.maxOfflineSongs &&
                          offline.contains(songs[index].videoId)
                      ? 'Available offline'
                      : 'Connect to play',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                trailing:
                    loading == songs[index].videoId
                        ? const Icon(Icons.graphic_eq_rounded)
                        : ValueListenableBuilder<int>(
                          valueListenable: PersonalLibrary.instance.revision,
                          builder:
                              (context, _, __) => IconButton(
                                tooltip:
                                    PersonalLibrary.instance.isLiked(
                                          songs[index].videoId,
                                        )
                                        ? 'Unlike'
                                        : 'Like',
                                icon: Icon(
                                  PersonalLibrary.instance.isLiked(
                                        songs[index].videoId,
                                      )
                                      ? Icons.favorite
                                      : Icons.favorite_border,
                                ),
                                onPressed: () async {
                                  try {
                                    await PersonalLibrary.instance.toggleLike(
                                      songs[index],
                                    );
                                  } catch (_) {
                                    if (context.mounted)
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Could not update likes.',
                                          ),
                                        ),
                                      );
                                  }
                                },
                              ),
                        ),
              ),
            ),
          ),
        const SizedBox(height: 120),
      ],
    );
  }
}
