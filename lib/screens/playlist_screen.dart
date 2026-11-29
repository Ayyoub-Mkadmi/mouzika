import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:mouzika/screens/playlist_details_screen.dart'; // Assuming correct path
import '../models/playlist.dart'; // Assuming correct path
import '../services/playlist_repository.dart';
import '../theme/mouzika_tokens.dart';
import '../widgets/design_system/mouzika_button.dart';
import '../widgets/design_system/playlist_artwork.dart';

class PlaylistScreen extends StatefulWidget {
  const PlaylistScreen({super.key});

  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends State<PlaylistScreen>
    with SingleTickerProviderStateMixin {
  List<Playlist> _playlists = [];
  bool _isLoading = true;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _loadPlaylists();
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _loadPlaylists() async {
    setState(() {
      _isLoading = true;
    });

    final playlists = await PlaylistRepository.instance.load();

    setState(() {
      _playlists = playlists;
      _isLoading = false;
    });
  }

  void _createPlaylist() async {
    final nameController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Text(
              'Create playlist',
              style: Theme.of(dialogContext).textTheme.titleLarge?.copyWith(
                fontFamily: 'BarlowCondensed',
                fontWeight: FontWeight.w700,
              ),
            ),
            content: Form(
              key: formKey,
              child: TextFormField(
                controller: nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Playlist name',
                  hintText: 'Give your playlist a name',
                ),
                validator:
                    (value) =>
                        value?.trim().isNotEmpty == true
                            ? null
                            : 'Enter a playlist name.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              MouzikaButton(
                label: 'Create',
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final name = nameController.text.trim();
                  final created = Playlist(name: name, songs: []);
                  Playlist saved;
                  try {
                    saved = await PlaylistRepository.instance.put(created);
                  } catch (_) {
                    if (mounted)
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Could not save playlist. Try again.'),
                        ),
                      );
                    return;
                  }
                  if (!mounted) return;
                  setState(() => _playlists = [..._playlists, saved]);
                  HapticFeedback.mediumImpact();
                  Navigator.pop(dialogContext);
                },
              ),
            ],
          ),
    );
    nameController.dispose();
  }

  void _navigateToDetail(Playlist playlist, int index) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => PlaylistDetailScreen(
              playlist: playlist,
              onPlaylistUpdated: (updated) async {
                final saved = await PlaylistRepository.instance.put(updated);
                if (mounted) setState(() => _playlists[index] = saved);
                return saved;
              },
            ),
      ),
    );
  }

  // Modified to return Future<bool?> for Dismissible confirmation
  Future<bool?> _confirmDeletePlaylist(int index) async {
    final theme = Theme.of(context);
    final playlistName = _playlists[index].name;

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
              'Delete Playlist',
              style: theme.textTheme.titleLarge?.copyWith(
                fontFamily: 'BarlowCondensed',
                fontWeight: FontWeight.w700,
              ),
            ),
            content: Text(
              'Are you sure you want to delete "$playlistName"?',
              style: theme.textTheme.bodyMedium,
            ),
            actions: [
              TextButton(
                onPressed:
                    () =>
                        Navigator.pop(context, false), // Return false on cancel
                child: const Text('Cancel'),
              ),
              MouzikaButton(
                label: 'Delete playlist',
                variant: MouzikaButtonVariant.destructive,
                onPressed: () async {
                  final deleted = _playlists[index];
                  try {
                    await PlaylistRepository.instance.remove(
                      deleted.id,
                      expectedVersion: deleted.version,
                    );
                  } catch (_) {
                    if (mounted)
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Could not delete playlist. Try again.',
                          ),
                        ),
                      );
                    return;
                  }
                  if (!mounted) return;
                  setState(() => _playlists.removeAt(index));
                  HapticFeedback.mediumImpact();
                  Navigator.pop(context, true);
                },
              ),
            ],
          ),
    );
  }

  Widget _buildEmptyState() {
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
                Icons.queue_music,
                color: theme.colorScheme.onSecondary,
                size: 60,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              "No Playlists Yet",
              style: theme.textTheme.headlineSmall?.copyWith(
                fontFamily: 'BarlowCondensed',
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                "Create playlists to organize your favorite music",
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 32),
            MouzikaButton(
              icon: Icons.add,
              label: 'Create playlist',
              onPressed: _createPlaylist,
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
          Text("Loading playlists…", style: theme.textTheme.titleMedium),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isLoading) {
      return _buildLoadingState();
    }

    if (_playlists.isEmpty) {
      return _buildEmptyState();
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        tooltip: 'Create playlist',
        onPressed: _createPlaylist,
        backgroundColor: theme.colorScheme.secondary,
        foregroundColor: theme.colorScheme.onSecondary,
        child: const Icon(Icons.add),
      ),
      body: AnimationLimiter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ListView.builder(
            physics: const BouncingScrollPhysics(),
            itemCount: _playlists.length,
            itemBuilder: (context, index) {
              final playlist = _playlists[index];
              final itemKey = ValueKey<String>(
                playlist.name + index.toString(),
              ); // Unique key

              return AnimationConfiguration.staggeredList(
                position: index,
                duration: const Duration(milliseconds: 450),
                child: SlideAnimation(
                  verticalOffset: 50.0,
                  child: FadeInAnimation(
                    // Wrap the item with Dismissible
                    child: Dismissible(
                      key: itemKey,
                      direction: DismissDirection.endToStart, // Swipe left
                      confirmDismiss: (direction) async {
                        // Show confirmation dialog
                        return await _confirmDeletePlaylist(index);
                      },
                      // Background shown when swiping
                      background: Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        color: theme.colorScheme.error,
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
                      // The actual playlist item widget
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 16),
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
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => _navigateToDetail(playlist, index),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  PlaylistArtwork(playlist: playlist, size: 60),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          playlist.name,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                              ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${playlist.songs.length} song${playlist.songs.length != 1 ? 's' : ''}',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color:
                                                    theme
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.arrow_forward_ios_rounded,
                                    size: 18,
                                    color: theme.colorScheme.onSurfaceVariant,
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
            },
          ),
        ),
      ),
    );
  }
}
