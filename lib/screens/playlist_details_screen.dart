import '../services/playback_actions.dart';
import 'dart:math';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart'; // Import Hive
import 'package:mouzika/models/track.dart'; // Import Track model
import 'package:mouzika/screens/song_picker_screen.dart';
import '../models/playlist.dart';
import '../models/track_id.dart';
import '../services/playlist_repository.dart';
import '../models/video_result.dart';
import '../services/personal_library.dart';
import '../theme/mouzika_tokens.dart';
import '../widgets/design_system/mouzika_button.dart';
import '../widgets/design_system/track_artwork.dart';

class PlaylistDetailScreen extends StatefulWidget {
  final Playlist playlist;
  final Future<Playlist> Function(Playlist) onPlaylistUpdated;

  const PlaylistDetailScreen({
    super.key,
    required this.playlist,
    required this.onPlaylistUpdated,
  });

  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen>
    with SingleTickerProviderStateMixin {
  late Playlist _playlist;
  bool _isLoading = true; // Start loading to filter playlist initially
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Box<Track> _trackBox; // Hive box for tracks

  @override
  void initState() {
    super.initState();
    _playlist = widget.playlist.copyWith();
    _trackBox = Hive.box<Track>('tracks'); // Open track box
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    // Call async initialization
    _initializeAndFilterPlaylist();
  }

  Future<void> _initializeAndFilterPlaylist() async {
    await _filterPlaylistSongs(); // Filter songs based on file existence
    if (mounted) {
      setState(() {
        _isLoading = false; // Stop loading after filtering
      });
      _animationController.forward(); // Start animation after loading
    }
  }

  // New function to filter playlist songs based on file existence
  Future<void> _filterPlaylistSongs() async {
    // Missing files are recoverable references. Never silently delete them
    // merely because a removable volume or download is temporarily absent.
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _saveFailure(Object error, String fallback) async {
    if (error is PlaylistConflictException) {
      final latest = await PlaylistRepository.instance.load();
      final matches = latest.where((item) => item.id == _playlist.id);
      if (matches.isNotEmpty && mounted) {
        setState(() => _playlist = matches.first);
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error is PlaylistConflictException
              ? 'Playlist changed elsewhere. Latest version loaded; retry your edit.'
              : fallback,
        ),
      ),
    );
  }

  // FIXED: Updated function to only remove song from playlist, not delete from library
  Future<void> _removeSong(int index) async {
    if (index < 0 || index >= _playlist.songs.length) return; // Bounds check

    // Only remove the song from the playlist's songs list
    final next = List<String>.from(_playlist.songs)..removeAt(index);
    try {
      final saved = await widget.onPlaylistUpdated(
        _playlist.copyWith(songs: next),
      );
      if (mounted) setState(() => _playlist = saved);
    } catch (error) {
      await _saveFailure(error, 'Could not save playlist change.');
      return;
    }

    // Show confirmation
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Song removed from playlist',
            style: GoogleFonts.poppins(),
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.orange[700],
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  Future<void> _addSongs() async {
    // No need to set _isLoading here, handled by Navigator push
    final selected = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(builder: (_) => const SongPickerScreen()),
    );

    if (selected != null && selected.isNotEmpty) {
      bool addedNew = false;
      final next = List<String>.from(_playlist.songs);
      {
        for (var path in selected) {
          final ref = TrackId.fromLegacy(path, _trackBox.values)?.value ?? path;
          if (!next.contains(ref)) {
            next.add(ref);
            addedNew = true;
          }
        }
      }
      if (addedNew) {
        try {
          final saved = await widget.onPlaylistUpdated(
            _playlist.copyWith(songs: next),
          );
          if (mounted) setState(() => _playlist = saved);
        } catch (error) {
          await _saveFailure(error, 'Could not add songs. Try again.');
          return;
        }
      }

      // Show confirmation
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added ${selected.length} song${selected.length > 1 ? 's' : ''} to playlist',
            style: GoogleFonts.poppins(),
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.green[700],
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  Future<void> _playSong(int index) async {
    if (index < 0 || index >= _playlist.songs.length) return; // Bounds check
    HapticFeedback.lightImpact();
    // Filter list again just before playing to ensure files exist
    final playableFiles =
        _playlist.songs
            .map((ref) => TrackId.localPath(ref))
            .whereType<String>()
            .map(File.new)
            .where((file) => file.existsSync())
            .toList();

    // Find the new index in the filtered list
    final currentPath = TrackId.localPath(_playlist.songs[index]);
    final playableIndex = playableFiles.indexWhere(
      (file) => file.path == currentPath,
    );

    if (playableIndex != -1) {
      await playLocalTracks(
        context,
        playableFiles,
        initialIndex: playableIndex,
      );
    } else {
      // Handle case where the selected song file was deleted just before playing
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Song file not found.', style: GoogleFonts.poppins()),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.orange[700],
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      // Optionally refresh the list here
      _filterPlaylistSongs();
    }
  }

  Future<void> _playAll() async {
    if (_playlist.songs.isEmpty) return;
    HapticFeedback.mediumImpact();
    // Filter list again just before playing to ensure files exist
    final playableFiles =
        _playlist.songs
            .map((ref) => TrackId.localPath(ref))
            .whereType<String>()
            .map(File.new)
            .where((file) => file.existsSync())
            .toList();

    if (playableFiles.isNotEmpty) {
      await playLocalTracks(context, playableFiles, initialIndex: 0);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No playable songs found in playlist.',
            style: GoogleFonts.poppins(),
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.orange[700],
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      // Optionally refresh the list here
      _filterPlaylistSongs();
    }
  }

  Future<void> _playShuffled() async {
    final files =
        _playlist.songs
            .map(TrackId.localPath)
            .whereType<String>()
            .map(File.new)
            .where((file) => file.existsSync())
            .toList()
          ..shuffle(Random());
    if (files.isNotEmpty) await playLocalTracks(context, files);
  }

  Future<void> _moveSong(int from, int to) async {
    if (to < 0 || to >= _playlist.songs.length) return;
    final next = List<String>.from(_playlist.songs);
    final song = next.removeAt(from);
    next.insert(to, song);
    try {
      final saved = await widget.onPlaylistUpdated(
        _playlist.copyWith(songs: next),
      );
      if (mounted) setState(() => _playlist = saved);
    } catch (error) {
      await _saveFailure(error, 'Could not reorder playlist.');
    }
  }

  Future<void> _editMetadata() async {
    final name = TextEditingController(text: _playlist.name);
    final description = TextEditingController(text: _playlist.description);
    final result = await showDialog<(String, String)>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Edit playlist'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                TextField(
                  controller: description,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () {
                  if (name.text.trim().isNotEmpty)
                    Navigator.pop(context, (
                      name.text.trim(),
                      description.text.trim(),
                    ));
                },
                child: const Text('Save'),
              ),
            ],
          ),
    );
    if (result != null) {
      try {
        final next = _playlist.copyWith(
          name: result.$1,
          description: result.$2,
        );
        final saved = await widget.onPlaylistUpdated(next);
        if (mounted) setState(() => _playlist = saved);
      } catch (error) {
        await _saveFailure(error, 'Could not save playlist details.');
      }
    }
    name.dispose();
    description.dispose();
  }

  Future<void> _chooseArtwork() async {
    final ref = await showDialog<String>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Choose playlist cover'),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final song in _playlist.songs)
                    ListTile(
                      title: Text(
                        TrackId.downloadedTrack(song)?.title ?? song,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.pop(context, song),
                    ),
                ],
              ),
            ),
          ),
    );
    if (ref == null) return;
    try {
      final next = _playlist.copyWith(artworkRef: ref);
      final saved = await widget.onPlaylistUpdated(next);
      if (mounted) setState(() => _playlist = saved);
    } catch (error) {
      await _saveFailure(error, 'Could not save playlist cover.');
    }
  }

  String _formatFileName(String fileName) {
    // Remove .mp3 extension
    String name = fileName.replaceFirst(
      RegExp(r'\.(mp3|m4a)$', caseSensitive: false),
      '',
    );

    // Replace underscores with spaces
    name = name.replaceAll('_', ' ');

    return name;
  }

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);

    return FadeTransition(
      opacity: _fadeAnimation,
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
                Icons.music_off,
                color: theme.colorScheme.onSecondary,
                size: 54,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              "No songs yet",
              style: theme.textTheme.headlineSmall?.copyWith(
                fontFamily: 'BarlowCondensed',
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                "Add downloaded songs to this playlist to start listening.",
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 32),
            MouzikaButton(
              icon: Icons.add,
              label: 'Add songs',
              onPressed: _addSongs,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState(BuildContext context) {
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
          Text("Loading playlist…", style: theme.textTheme.titleMedium),
        ],
      ),
    );
  }

  Widget _buildFallbackIcon(BuildContext context) {
    return TrackArtwork(size: 50);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaffoldBackgroundColor = theme.scaffoldBackgroundColor;

    return Scaffold(
      backgroundColor: scaffoldBackgroundColor, // Use theme background
      appBar: AppBar(
        backgroundColor: scaffoldBackgroundColor, // Use theme background
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          _playlist.name,
          style: theme.textTheme.titleLarge?.copyWith(
            fontFamily: 'BarlowCondensed',
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            tooltip: 'Edit playlist',
            onPressed: _editMetadata,
          ),
          IconButton(
            icon: const Icon(Icons.image),
            tooltip: 'Choose cover',
            onPressed: _chooseArtwork,
          ),
          IconButton(
            icon: const Icon(Icons.shuffle),
            tooltip: 'Shuffle playlist',
            onPressed: _playShuffled,
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: _addSongs,
            tooltip: 'Add songs',
          ),
        ],
      ),
      floatingActionButton:
          _playlist.songs.isNotEmpty
              ? FloatingActionButton(
                tooltip: 'Play all songs',
                onPressed: _playAll,
                backgroundColor: theme.colorScheme.secondary,
                foregroundColor: theme.colorScheme.onSecondary,
                child: const Icon(Icons.play_arrow),
              )
              : null,
      body:
          _isLoading
              ? _buildLoadingState(context)
              : _playlist.songs.isEmpty
              ? _buildEmptyState(context)
              : AnimationLimiter(
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _playlist.songs.length,
                  physics: const BouncingScrollPhysics(),
                  itemBuilder: (context, index) {
                    if (index >= _playlist.songs.length) {
                      return const SizedBox.shrink(); // Safety check
                    }
                    final ref = _playlist.songs[index];
                    final path = TrackId.localPath(ref) ?? ref;
                    final fileName = File(path).uri.pathSegments.last;
                    final matches = _trackBox.values.where(
                      (track) => track.mp3Path == path,
                    );
                    final formattedName =
                        matches.isEmpty
                            ? _formatFileName(fileName)
                            : matches.first.title;

                    // Try to find thumbnail path by replacing mp3 with jpg in the path
                    final String potentialThumbPath = path
                        .replaceAll('/mp3s/', '/thumbnails/')
                        .replaceFirst(
                          RegExp(r'\.(mp3|m4a)$', caseSensitive: false),
                          '.jpg',
                        );
                    final bool hasThumb = File(potentialThumbPath).existsSync();

                    return AnimationConfiguration.staggeredList(
                      position: index,
                      duration: const Duration(milliseconds: 450),
                      child: SlideAnimation(
                        verticalOffset: 50.0,
                        child: FadeInAnimation(
                          child: Dismissible(
                            key: ValueKey('$ref:$index'),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 20.0),
                              decoration: BoxDecoration(
                                color: Colors.red,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.delete,
                                color: Colors.white,
                              ),
                            ),
                            confirmDismiss: (direction) async {
                              // Show confirmation dialog
                              return await showDialog<bool>(
                                context: context,
                                builder: (BuildContext context) {
                                  return AlertDialog(
                                    shape: const RoundedRectangleBorder(
                                      borderRadius: BorderRadius.zero,
                                      side: BorderSide(
                                        width: MouzikaTokens.border,
                                      ),
                                    ),
                                    title: Text(
                                      'Remove from Playlist',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleLarge?.copyWith(
                                        fontFamily: 'BarlowCondensed',
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    content: Text(
                                      'Do you want to remove this song from the playlist?\n\nThe song will remain in your library.',
                                      style:
                                          Theme.of(
                                            context,
                                          ).textTheme.bodyMedium,
                                    ),
                                    actions: <Widget>[
                                      TextButton(
                                        onPressed:
                                            () => Navigator.of(
                                              context,
                                            ).pop(false),
                                        child: const Text('Cancel'),
                                      ),
                                      TextButton(
                                        onPressed:
                                            () =>
                                                Navigator.of(context).pop(true),
                                        child: const Text(
                                          'Remove from playlist',
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              );
                            },
                            onDismissed: (direction) {
                              _removeSong(index);
                            },
                            child: Container(
                              margin: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surface,
                                border: Border.all(
                                  color: theme.colorScheme.onSurface,
                                  width: MouzikaTokens.border,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: theme.colorScheme.onSurface,
                                    offset: const Offset(
                                      MouzikaTokens.shadowOffset,
                                      MouzikaTokens.shadowOffset,
                                    ),
                                  ),
                                ],
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                leading: ClipRRect(
                                  borderRadius: BorderRadius.zero,
                                  child: SizedBox(
                                    width: 50,
                                    height: 50,
                                    child:
                                        hasThumb
                                            ? Image.file(
                                              File(potentialThumbPath),
                                              fit: BoxFit.cover,
                                              errorBuilder:
                                                  (
                                                    context,
                                                    error,
                                                    stackTrace,
                                                  ) => _buildFallbackIcon(
                                                    context,
                                                  ),
                                            )
                                            : _buildFallbackIcon(context),
                                  ),
                                ),
                                title: Text(
                                  formattedName,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: PopupMenuButton<String>(
                                  tooltip: 'Song options',
                                  onSelected: (action) async {
                                    if (action == 'play') _playSong(index);
                                    if (action == 'up')
                                      _moveSong(index, index - 1);
                                    if (action == 'down')
                                      _moveSong(index, index + 1);
                                    if (action == 'like') {
                                      final track = TrackId.downloadedTrack(
                                        ref,
                                      );
                                      if (track != null) {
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
                                          if (mounted)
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
                                      }
                                    }
                                  },
                                  itemBuilder:
                                      (_) => [
                                        const PopupMenuItem(
                                          value: 'play',
                                          child: Text('Play'),
                                        ),
                                        if (TrackId.downloadedTrack(ref) !=
                                            null)
                                          const PopupMenuItem(
                                            value: 'like',
                                            child: Text('Like / unlike'),
                                          ),
                                        if (index > 0)
                                          const PopupMenuItem(
                                            value: 'up',
                                            child: Text('Move up'),
                                          ),
                                        if (index < _playlist.songs.length - 1)
                                          const PopupMenuItem(
                                            value: 'down',
                                            child: Text('Move down'),
                                          ),
                                      ],
                                ),
                                onTap: () => _playSong(index),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
    );
  }
}
