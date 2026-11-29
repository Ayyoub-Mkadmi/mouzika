import '../services/playback_actions.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart'; // Import Hive
import 'package:mouzika/models/track.dart'; // Import Track model
import 'package:mouzika/screens/song_picker_screen.dart';
import 'package:path/path.dart' as p;
import '../models/playlist.dart';
import '../theme/mouzika_tokens.dart';
import '../widgets/design_system/mouzika_button.dart';
import '../widgets/design_system/track_artwork.dart';

class PlaylistDetailScreen extends StatefulWidget {
  final Playlist playlist;
  final Function(Playlist) onPlaylistUpdated;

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
    _playlist = widget.playlist; // Initial assignment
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
    final originalPaths = List<String>.from(_playlist.songs);
    final validSongPaths = <String>[];
    bool changed = false;

    for (final path in originalPaths) {
      final file = File(path);
      if (await file.exists()) {
        validSongPaths.add(path);
      } else {
        changed = true; // Mark that a change occurred
      }
    }

    // If any songs were removed because the file didn't exist
    if (changed && mounted) {
      setState(() {
        _playlist.songs = validSongPaths;
      });
      widget.onPlaylistUpdated(_playlist); // Persist the filtered list
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  // FIXED: Updated function to only remove song from playlist, not delete from library
  Future<void> _removeSong(int index) async {
    if (index < 0 || index >= _playlist.songs.length) return; // Bounds check

    // Only remove the song from the playlist's songs list
    if (mounted) {
      setState(() {
        _playlist.songs.removeAt(index);
      });
      widget.onPlaylistUpdated(_playlist); // Notify parent of playlist update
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
      setState(() {
        for (var path in selected) {
          if (!_playlist.songs.contains(path)) {
            _playlist.songs.add(path);
            addedNew = true;
          }
        }
      });
      if (addedNew) {
        widget.onPlaylistUpdated(_playlist);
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
            .map((path) => File(path))
            .where((file) => file.existsSync())
            .toList();

    // Find the new index in the filtered list
    final currentPath = _playlist.songs[index];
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
            .map((path) => File(path))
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

  String _formatFileName(String fileName) {
    // Remove .mp3 extension
    String name = fileName.replaceFirst(RegExp(r'\.(mp3|m4a)$', caseSensitive: false), '');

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
    final primaryColor = theme.colorScheme.primary;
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
                    final path = _playlist.songs[index];
                    final fileName = p.basename(path);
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
                        .replaceFirst(RegExp(r'\.(mp3|m4a)$', caseSensitive: false), '.jpg');
                    final bool hasThumb = File(potentialThumbPath).existsSync();

                    return AnimationConfiguration.staggeredList(
                      position: index,
                      duration: const Duration(milliseconds: 450),
                      child: SlideAnimation(
                        verticalOffset: 50.0,
                        child: FadeInAnimation(
                          child: Dismissible(
                            key: ValueKey(path), // Unique key for each item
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
                                trailing: IconButton(
                                  icon: Icon(
                                    Icons.play_circle_fill,
                                    color: primaryColor,
                                    size: 36,
                                  ),
                                  onPressed: () => _playSong(index),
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
