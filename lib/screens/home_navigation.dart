import 'package:flutter/material.dart';
import 'package:mouzika/screens/playlist_screen.dart';
import 'package:provider/provider.dart';
import '../providers/theme_provider.dart';
import '../theme/mouzika_tokens.dart';
import 'search_screen.dart';
import 'music_library_screen.dart';
import 'listening_history_screen.dart';
import 'now_playing_screen.dart';
import 'package:flutter/services.dart';
import 'package:sliding_up_panel/sliding_up_panel.dart';
import '../widgets/mini_player_widget.dart';
import 'package:mouzika/services/audio_player_manager.dart';
import 'package:mouzika/services/stream_loading_state.dart';
import 'package:just_audio/just_audio.dart';
import '../services/playback_coordinator.dart';

import '../widgets/panel_state_provider.dart';

final GlobalKey<_HomeNavigationState> homeNavKey =
    GlobalKey<_HomeNavigationState>();

class HomeNavigation extends StatefulWidget {
  const HomeNavigation({super.key});

  @override
  State<HomeNavigation> createState() => _HomeNavigationState();
}

class _HomeNavigationState extends State<HomeNavigation>
    with SingleTickerProviderStateMixin {
  int _selectedIndex = 0;
  late AnimationController _animationController;
  final PanelController _panelController = PanelController();
  final AudioPlayer _audioPlayer = AudioPlayerManager().audioPlayer;
  bool _isPanelOpen = false; // Track panel state

  static const List<String> _titles = [
    'Discover',
    'Library',
    'History',
    'Playlists',
  ];

  static const List<IconData> _icons = [
    Icons.search_rounded,
    Icons.library_music_rounded,
    Icons.history_rounded,
    Icons.queue_music_rounded,
  ];

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  void openNowPlayingPanel() {
    if (_panelController.isAttached && !_panelController.isPanelOpen) {
      _panelController.open();
    }
  }

  void _navigateToTab(int index) {
    if (_selectedIndex != index) {
      HapticFeedback.selectionClick();
      setState(() => _selectedIndex = index);
      _animationController.reset();
      _animationController.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Provider.of<ThemeProvider>(context).isDarkMode;
    final screenHeight = MediaQuery.of(context).size.height;
    final screenPadding = MediaQuery.of(context).padding;
    final appBarHeight = AppBar().preferredSize.height;
    final miniPlayerHeight = 65.0;

    final bottomNavBarHeight =
        kBottomNavigationBarHeight + screenPadding.bottom + 24;

    final panelMaxHeight =
        screenHeight - appBarHeight - screenPadding.top - bottomNavBarHeight;

    final screens = [
      const SearchScreen(),
      const MusicLibraryScreen(),
      const ListeningHistoryScreen(),
      const PlaylistScreen(),
    ];

    final appBar = AppBar(
      elevation: 0,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      title: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (Widget child, Animation<double> animation) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.0, 0.2),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: Text(
          _titles[_selectedIndex],
          key: ValueKey<String>(_titles[_selectedIndex]),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontFamily: 'BarlowCondensed',
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      centerTitle: true,
      actions: [
        ValueListenableBuilder<List<QueueEntry>>(
          valueListenable: PlaybackCoordinator().restorableQueue,
          builder:
              (context, entries, _) =>
                  entries.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                        tooltip: 'Resume queue',
                        icon: const Icon(Icons.playlist_play),
                        onPressed: () async {
                          try {
                            await PlaybackCoordinator().resumeRestoredQueue();
                          } catch (_) {
                            if (context.mounted)
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Could not resume the queue.'),
                                ),
                              );
                          }
                        },
                      ),
        ),
        IconButton(
          tooltip: isDark ? 'Switch to light theme' : 'Switch to dark theme',
          icon: Icon(
            isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
          ),
          onPressed: () {
            Provider.of<ThemeProvider>(context, listen: false).toggleTheme();
            HapticFeedback.lightImpact();
          },
        ),
      ],
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          isDark
              ? SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarIconBrightness: Brightness.light,
              )
              : SystemUiOverlayStyle.dark.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarIconBrightness: Brightness.dark,
              ),
      child: Scaffold(
        appBar: appBar,
        body: StreamBuilder<SequenceState?>(
          stream: _audioPlayer.sequenceStateStream,
          builder: (context, sequenceSnapshot) {
            final bool hasAudioSource =
                sequenceSnapshot.hasData &&
                sequenceSnapshot.data?.currentSource != null;
            return ValueListenableBuilder<bool>(
              valueListenable: StreamLoadingState().isLoading,
              builder: (context, isStreamLoading, _) {
                final bool showMiniPlayer = hasAudioSource || isStreamLoading;
                final double contentBottomPadding =
                    showMiniPlayer ? miniPlayerHeight : 0;

                return Stack(
                  children: [
                    // Main content area
                    Padding(
                      padding: EdgeInsets.only(bottom: contentBottomPadding),
                      child: IndexedStack(
                        index: _selectedIndex,
                        children: screens,
                      ),
                    ),
                    // SlidingUpPanel with PanelStateProvider
                    SlidingUpPanel(
                      controller: _panelController,
                      minHeight: showMiniPlayer ? miniPlayerHeight : 0,
                      maxHeight: panelMaxHeight,
                      panel: PanelStateProvider(
                        isPanelOpen: _isPanelOpen,
                        child: Builder(
                          builder:
                              (context) => NowPlayingScreen(
                                key: ValueKey(
                                  sequenceSnapshot.data?.currentSource,
                                ),
                              ),
                        ),
                      ),
                      collapsed: Builder(
                        builder:
                            (context) => MiniPlayerWidget(
                              key: ValueKey(
                                sequenceSnapshot.data?.currentSource,
                              ),
                              onTap: openNowPlayingPanel,
                            ),
                      ),
                      borderRadius: BorderRadius.zero,
                      backdropEnabled: true,
                      backdropOpacity: 0.5,
                      parallaxEnabled: true,
                      parallaxOffset: 0.1,
                      onPanelSlide: (position) {
                        // Update panel state based on position
                        final isOpen = position > 0.2;
                        if (_isPanelOpen != isOpen) {
                          setState(() => _isPanelOpen = isOpen);
                        }
                      },
                      body: null,
                    ),
                  ],
                );
              },
            );
          },
        ),
        bottomNavigationBar: StreamBuilder<SequenceState?>(
          stream: _audioPlayer.sequenceStateStream,
          builder: (context, sequenceSnapshot) {
            return Container(
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).colorScheme.onSurface,
                    width: MouzikaTokens.border,
                  ),
                ),
              ),
              child: SafeArea(
                top: false,
                left: false,
                right: false,
                bottom: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8.0,
                    vertical: 8.0,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      border: Border.all(
                        color: Theme.of(context).colorScheme.onSurface,
                        width: MouzikaTokens.border,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8.0,
                        vertical: 8.0,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: List.generate(
                          _icons.length,
                          (index) => Expanded(child: _buildNavItem(index)),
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
    );
  }

  Widget _buildNavItem(int index) {
    final isSelected = _selectedIndex == index;
    final theme = Theme.of(context);

    return InkWell(
      onTap: () => _navigateToTab(index),
      child: Semantics(
        button: true,
        selected: isSelected,
        label: _titles[index],
        child: AnimatedContainer(
          duration: MouzikaTokens.pressDuration,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          decoration: BoxDecoration(
            color:
                isSelected ? theme.colorScheme.secondary : Colors.transparent,
            border:
                isSelected
                    ? Border.all(
                      color: theme.colorScheme.onSurface,
                      width: MouzikaTokens.border,
                    )
                    : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _icons[index],
                color:
                    isSelected
                        ? theme.colorScheme.onSecondary
                        : theme.colorScheme.onSurfaceVariant,
                size: 22,
              ),
              const SizedBox(height: 2),
              Text(
                _titles[index],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color:
                      isSelected
                          ? theme.colorScheme.onSecondary
                          : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
