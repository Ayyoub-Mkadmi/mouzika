import '../services/playback_actions.dart';
import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:hive/hive.dart'; // Import Hive
import '../models/playlist.dart'; // Assuming correct path
import '../models/track_id.dart';
import '../services/playlist_repository.dart';
import '../models/track.dart'; // Import Track model
import '../models/video_result.dart';
import '../services/personal_library.dart';
import '../services/auto_play_service.dart';
import '../theme/mouzika_tokens.dart';
import '../widgets/design_system/track_artwork.dart';

class MusicLibraryScreen extends StatefulWidget {
  const MusicLibraryScreen({super.key});

  @override
  State<MusicLibraryScreen> createState() => _MusicLibraryScreenState();
}

class _MusicLibraryScreenState extends State<MusicLibraryScreen>
    with SingleTickerProviderStateMixin {
  List<File> _mp3Files = [];
  List<Playlist> _playlists = [];
  bool _isLoading = true;
  bool _showLiked = false;
  String _libraryQuery = '';
  bool _sortAlphabetically = false;
  late AnimationController _animationController;
  late Box<Track> _trackBox; // Hive box for tracks
  StreamSubscription<BoxEvent>? _tracksSubscription;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _initializeAndLoad();
    _animationController.forward();
  }

  Future<void> _initializeAndLoad() async {
    await _openHiveBox();
    _tracksSubscription = _trackBox.watch().listen((_) => _loadMusicFiles());
    await _loadMusicFiles();
    await _loadPlaylists();
  }

  Future<void> _openHiveBox() async {
    // Ensure the box is open before trying to access it
    // Hive.initFlutter() should be called ONLY ONCE in main.dart
    if (!Hive.isBoxOpen('tracks')) {
      // Assuming TrackAdapter is registered in main.dart
      _trackBox = await Hive.openBox<Track>('tracks');
    } else {
      _trackBox = Hive.box<Track>('tracks');
    }
    // Also open recently played box if needed for consistency
    if (!Hive.isBoxOpen('recently_played')) {
      await Hive.openBox<String>('recently_played');
    }
  }

  @override
  void dispose() {
    _tracksSubscription?.cancel();
    _animationController.dispose();
    // Hive boxes are typically kept open for the app's lifetime
    super.dispose();
  }

  Future<void> _loadMusicFiles() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
    });

    final directory = await getApplicationDocumentsDirectory();
    final musicDir = Directory('${directory.path}/mp3s');

    if (await musicDir.exists()) {
      final files =
          musicDir
              .listSync()
              .where(
                (file) =>
                    file is File &&
                    RegExp(
                      r'\.(mp3|m4a)$',
                      caseSensitive: false,
                    ).hasMatch(file.path),
              )
              .cast<File>()
              .toList();
      final titles = {
        for (final track in _trackBox.values) track.mp3Path: track.title,
      };
      files.sort(
        (a, b) =>
            (titles[a.path] ?? a.uri.pathSegments.last).toLowerCase().compareTo(
              (titles[b.path] ?? b.uri.pathSegments.last).toLowerCase(),
            ),
      );
      if (!mounted) return;
      setState(() {
        _mp3Files = files;
        _isLoading = false;
      });
    } else {
      await musicDir.create(recursive: true);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _loadPlaylists() async {
    final playlists = await PlaylistRepository.instance.load();
    setState(() {
      _playlists = playlists;
    });
  }

  void _addToPlaylist(File file) {
    final filePath = file.path;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final track = _findTrackByPath(filePath);

    if (track == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Error: Track metadata not found.',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? Colors.grey[850] : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        if (_playlists.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.playlist_add,
                  size: 48,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
                const SizedBox(height: 16),
                Text(
                  'No playlists available',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Create a playlist first to add songs',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    // Consider navigating to playlist screen or showing create dialog
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).primaryColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  child: Text(
                    'Create Playlist',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w500),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Add to Playlist',
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _playlists.length,
                physics: const BouncingScrollPhysics(),
                itemBuilder: (context, index) {
                  final playlist = _playlists[index];
                  // Use track.key for checking if added
                  final reference = TrackId.youtube(track.videoId).value;
                  final alreadyAdded =
                      playlist.songs.contains(reference) ||
                      playlist.songs.contains(track.mp3Path);

                  return AnimationConfiguration.staggeredList(
                    position: index,
                    duration: const Duration(milliseconds: 375),
                    child: SlideAnimation(
                      verticalOffset: 50.0,
                      child: FadeInAnimation(
                        child: ListTile(
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors:
                                    alreadyAdded
                                        ? [Colors.grey[400]!, Colors.grey[600]!]
                                        : [
                                          Theme.of(
                                            context,
                                          ).primaryColor.withOpacity(0.7),
                                          Theme.of(context).primaryColor,
                                        ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              alreadyAdded ? Icons.check : Icons.playlist_add,
                              color: Colors.white,
                            ),
                          ),
                          title: Text(
                            playlist.name,
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w500,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          subtitle: Text(
                            '${playlist.songs.length} song${playlist.songs.length != 1 ? 's' : ''}',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color:
                                  isDark ? Colors.grey[400] : Colors.grey[600],
                            ),
                          ),
                          enabled: !alreadyAdded,
                          onTap:
                              alreadyAdded
                                  ? null
                                  : () async {
                                    final next = playlist.copyWith(
                                      songs: [...playlist.songs, reference],
                                    );
                                    Playlist saved;
                                    try {
                                      saved = await PlaylistRepository.instance
                                          .put(next);
                                    } catch (_) {
                                      if (mounted)
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Could not add song. Try again.',
                                            ),
                                          ),
                                        );
                                      return;
                                    }
                                    if (!mounted) return;
                                    setState(() => _playlists[index] = saved);
                                    Navigator.pop(context);

                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Added "${track.title}" to "${playlist.name}"',
                                          style: GoogleFonts.poppins(),
                                        ),
                                        behavior: SnackBarBehavior.floating,
                                        backgroundColor: Colors.green[700],
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  },
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16), // Add some padding at the bottom
          ],
        );
      },
    );
  }

  String _formatFileName(String fileName) {
    String name = fileName.replaceFirst(
      RegExp(r'\.(mp3|m4a)$', caseSensitive: false),
      '',
    );
    name = name.replaceAll('_', ' ');
    return name;
  }

  Track? _findTrackByPath(String mp3Path) {
    try {
      return _trackBox.values.firstWhere((t) => t.mp3Path == mp3Path);
    } catch (e) {
      print("Track not found in Hive for path: $mp3Path");
      return null;
    }
  }

  Future<bool?> _confirmDeleteSong(File file) async {
    final theme = Theme.of(context);
    final track = _findTrackByPath(file.path);
    final trackTitle =
        track?.title ?? _formatFileName(file.path.split('/').last);

    return await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            backgroundColor: theme.colorScheme.surface,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
              side: BorderSide(width: MouzikaTokens.border),
            ),
            title: Text(
              'Delete song',
              style: theme.textTheme.titleLarge?.copyWith(
                fontFamily: 'BarlowCondensed',
                fontWeight: FontWeight.w700,
              ),
            ),
            content: Text(
              'Are you sure you want to delete "$trackTitle"? This will remove the file permanently.',
              style: theme.textTheme.bodyMedium,
            ),
            actions: [
              TextButton(
                onPressed:
                    () =>
                        Navigator.pop(context, false), // Return false on cancel
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                  foregroundColor: theme.colorScheme.onError,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                    side: BorderSide(width: MouzikaTokens.border),
                  ),
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
    );
  }

  Future<void> _performDeleteSong(File file) async {
    final track = _findTrackByPath(file.path);
    final trackKey = track?.key;
    final thumbPath = track?.thumbPath;

    try {
      // Remove path-only references before deleting the file. Canonical IDs
      // remain playable remotely and are deliberately retained.
      await PlaylistRepository.instance.removeDownloadedLocation(
        file.path,
        track?.videoId,
      );
      // 1. Delete MP3 file
      if (await file.exists()) {
        await file.delete();
        print("Deleted MP3: ${file.path}");
      }

      // 2. Delete Thumbnail file
      if (thumbPath != null && thumbPath.isNotEmpty) {
        final thumbFile = File(thumbPath);
        if (await thumbFile.exists()) {
          await thumbFile.delete();
          print("Deleted Thumbnail: $thumbPath");
        }
      }

      // 3. Remove from Hive Box
      if (trackKey != null && _trackBox.containsKey(trackKey)) {
        await _trackBox.delete(trackKey);
        print("Deleted track from Hive: key $trackKey");
      }

      // Refresh references after the repository's coordinated path cleanup.
      await _loadPlaylists();

      // 5. Remove from Recently Played (if implemented)
      final recentBox = Hive.box<String>('recently_played');
      if (trackKey != null && recentBox.values.contains(trackKey)) {
        // Find the entry and delete it by its index/key in the recent box
        var entries = recentBox.toMap().entries.where(
          (entry) => entry.value == trackKey,
        );
        for (var entry in entries) {
          await recentBox.delete(entry.key);
        }
        print("Removed track key $trackKey from recently played");
      }

      // 6. Update UI State
      setState(() {
        _mp3Files.remove(file);
      });

      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '"${track?.title ?? 'Song'}" deleted successfully.',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: Colors.green[700],
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      print("Error deleting song: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Error deleting song: $e',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _buildMusicItem(File file, int index, List<File> allFiles) {
    final fileName = file.path.split('/').last;
    final formattedName =
        _findTrackByPath(file.path)?.title ?? _formatFileName(fileName);
    final track = _findTrackByPath(file.path);
    final thumbPath = track?.thumbPath ?? '';
    final hasThumb = thumbPath.isNotEmpty && File(thumbPath).existsSync();
    final itemKey = ValueKey<String>(file.path); // Unique key for Dismissible

    return AnimationConfiguration.staggeredList(
      position: index,
      duration: const Duration(milliseconds: 450),
      child: SlideAnimation(
        verticalOffset: 50.0,
        child: FadeInAnimation(
          // Wrap with Dismissible for swipe-to-delete
          child: Dismissible(
            key: itemKey,
            direction: DismissDirection.endToStart, // Swipe left to delete
            confirmDismiss: (direction) async {
              return await _confirmDeleteSong(file);
            },
            onDismissed: (direction) {
              // Perform actual deletion after confirmation
              _performDeleteSong(file);
            },
            background: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.red.shade400, Colors.red.shade700],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(
                    Icons.delete_sweep_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Delete',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
            // The actual music item content
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border.all(
                  color: Theme.of(context).colorScheme.onSurface,
                  width: MouzikaTokens.border,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(context).colorScheme.onSurface,
                    offset: const Offset(
                      MouzikaTokens.shadowOffset,
                      MouzikaTokens.shadowOffset,
                    ),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () async {
                    HapticFeedback.lightImpact();
                    // Corrected method call
                    await playLocalTracks(
                      context,
                      allFiles,
                      initialIndex: index,
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: Theme.of(context).colorScheme.onSurface,
                              width: MouzikaTokens.border,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.zero,
                            child:
                                hasThumb
                                    ? Image.file(
                                      File(thumbPath),
                                      fit: BoxFit.cover,
                                      errorBuilder:
                                          (context, error, stackTrace) =>
                                              _buildFallbackIcon(),
                                    )
                                    : _buildFallbackIcon(),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track?.title ??
                                    formattedName, // Use Hive title if available
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(
                                    Icons.music_note,
                                    size: 14,
                                    color:
                                        Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    "Local Music",
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        _buildActionButton(
                          icon: Icons.playlist_add,
                          color: Theme.of(context).colorScheme.primary,
                          onPressed: () => _addToPlaylist(file),
                        ),
                        const SizedBox(width: 8),
                        track == null || track.videoId.isEmpty
                            ? const SizedBox.shrink()
                            : ValueListenableBuilder<int>(
                              valueListenable:
                                  PersonalLibrary.instance.revision,
                              builder:
                                  (context, _, __) => _buildActionButton(
                                    icon:
                                        PersonalLibrary.instance.isLiked(
                                              track.videoId,
                                            )
                                            ? Icons.favorite
                                            : Icons.favorite_border,
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                    onPressed: () async {
                                      try {
                                        await PersonalLibrary.instance.toggleLike(
                                          VideoResult(
                                            videoId: track.videoId,
                                            title: track.title,
                                            thumbnailUrl:
                                                'https://i.ytimg.com/vi/${track.videoId}/mqdefault.jpg',
                                            duration: track.duration,
                                          ),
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
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackIcon() {
    return TrackArtwork(size: 60);
  }

  Widget _buildActionButton({
    required IconData icon,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return Container(
      width: MouzikaTokens.controlTarget,
      height: MouzikaTokens.controlTarget,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondary,
        border: Border.all(
          color: Theme.of(context).colorScheme.onSurface,
          width: MouzikaTokens.border,
        ),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.onSurface,
            offset: const Offset(2, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          child: Icon(
            icon,
            color: Theme.of(context).colorScheme.onSecondary,
            size: 24,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final theme = Theme.of(context);
    return FadeTransition(
      opacity: _animationController, // Use controller directly for fade
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 104,
              height: 104,
              decoration: BoxDecoration(
                color: theme.colorScheme.secondary,
                border: Border.all(
                  color: theme.colorScheme.onSurface,
                  width: MouzikaTokens.borderEmphasis,
                ),
                boxShadow: [
                  BoxShadow(
                    color: theme.colorScheme.onSurface,
                    offset: const Offset(5, 5),
                  ),
                ],
              ),
              child: Icon(
                Icons.library_music_outlined,
                color: theme.colorScheme.onSecondary,
                size: 54,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              "Your library is empty",
              style: theme.textTheme.headlineSmall?.copyWith(
                fontFamily: 'BarlowCondensed',
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                "Download songs from the search screen to add them here.",
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(
            color: theme.colorScheme.primary,
            strokeWidth: 3,
          ),
          const SizedBox(height: 24),
          Text("Loading music library…", style: theme.textTheme.titleMedium),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return _buildLoadingState();
    }

    final files =
        _mp3Files.where((file) {
          final title =
              _findTrackByPath(file.path)?.title ?? file.uri.pathSegments.last;
          return title.toLowerCase().contains(_libraryQuery.toLowerCase());
        }).toList();
    if (_sortAlphabetically) {
      files.sort((a, b) {
        final first = _findTrackByPath(a.path)?.title ?? a.path;
        final second = _findTrackByPath(b.path)?.title ?? b.path;
        return first.toLowerCase().compareTo(second.toLowerCase());
      });
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search your library',
            ),
            onChanged: (value) => setState(() => _libraryQuery = value),
          ),
        ),
        Row(
          children: [
            const SizedBox(width: 16),
            ChoiceChip(
              label: const Text('Downloads'),
              selected: !_showLiked,
              onSelected: (_) => setState(() => _showLiked = false),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('Liked'),
              selected: _showLiked,
              onSelected: (_) => setState(() => _showLiked = true),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Sort alphabetically',
              icon: Icon(
                _sortAlphabetically ? Icons.sort_by_alpha : Icons.sort,
              ),
              onPressed:
                  () => setState(
                    () => _sortAlphabetically = !_sortAlphabetically,
                  ),
            ),
          ],
        ),
        Expanded(
          child:
              _showLiked
                  ? ValueListenableBuilder<int>(
                    valueListenable: PersonalLibrary.instance.revision,
                    builder:
                        (context, _, __) => FutureBuilder<List<VideoResult>>(
                          future: PersonalLibrary.instance.likedTracks(),
                          builder: (context, snapshot) {
                            if (!snapshot.hasData)
                              return const Center(
                                child: CircularProgressIndicator(),
                              );
                            final liked =
                                snapshot.data!
                                    .where(
                                      (item) =>
                                          item.title.toLowerCase().contains(
                                            _libraryQuery.toLowerCase(),
                                          ),
                                    )
                                    .toList();
                            if (_sortAlphabetically)
                              liked.sort((a, b) => a.title.compareTo(b.title));
                            if (liked.isEmpty)
                              return const Center(
                                child: Text('No liked songs yet'),
                              );
                            return ListView.builder(
                              itemCount: liked.length,
                              itemBuilder: (context, index) {
                                final video = liked[index];
                                return ListTile(
                                  leading: SizedBox.square(
                                    dimension: 48,
                                    child: Image.network(
                                      video.thumbnailUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder:
                                          (_, __, ___) =>
                                              const Icon(Icons.music_note),
                                    ),
                                  ),
                                  title: Text(
                                    video.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(video.channelTitle),
                                  onTap: () async {
                                    try {
                                      await AutoPlayService().startSession(
                                        video,
                                      );
                                    } catch (_) {
                                      if (context.mounted)
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Song unavailable. Try again.',
                                            ),
                                          ),
                                        );
                                    }
                                  },
                                  trailing: IconButton(
                                    tooltip: 'Unlike',
                                    icon: const Icon(Icons.favorite),
                                    onPressed: () async {
                                      try {
                                        await PersonalLibrary.instance
                                            .toggleLike(video);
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
                                );
                              },
                            );
                          },
                        ),
                  )
                  : files.isEmpty
                  ? _buildEmptyState()
                  : AnimationLimiter(
                    child: ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      itemCount: files.length,
                      itemBuilder:
                          (context, index) =>
                              _buildMusicItem(files[index], index, files),
                    ),
                  ),
        ),
      ],
    );
  }
}
