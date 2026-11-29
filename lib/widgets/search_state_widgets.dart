import 'package:flutter/material.dart';

import '../theme/mouzika_tokens.dart';
import 'design_system/mouzika_button.dart';
import 'design_system/mouzika_card.dart';

class SearchStateWidgets {
  static Widget buildEmptyState(
    BuildContext context,
    Animation<double> fadeAnimation,
    VoidCallback onClearSearch,
  ) {
    final theme = Theme.of(context);
    return FadeTransition(
      opacity: fadeAnimation,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(MouzikaTokens.space6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _stateArtwork(context, Icons.search_off_rounded),
              const SizedBox(height: MouzikaTokens.space6),
              Text(
                'No results found',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontFamily: 'BarlowCondensed',
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: MouzikaTokens.space2),
              Text(
                'Try a different song, artist, or album.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: MouzikaTokens.space6),
              MouzikaButton(
                label: 'Back to discovery',
                icon: Icons.arrow_back_rounded,
                onPressed: onClearSearch,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget buildErrorState(
    BuildContext context,
    String errorMessage,
    VoidCallback onRetry,
  ) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(MouzikaTokens.space6),
        child: MouzikaCard(
          variant: MouzikaCardVariant.raised,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.wifi_off_rounded,
                size: 44,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: MouzikaTokens.space3),
              Text(
                'Connection issue',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: MouzikaTokens.space2),
              Text(
                errorMessage,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: MouzikaTokens.space4),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Check your connection or try a simpler search.'),
              ),
              const SizedBox(height: MouzikaTokens.space4),
              MouzikaButton(
                label: 'Try again',
                icon: Icons.refresh_rounded,
                onPressed: onRetry,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget buildLoadingState(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 48,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: MouzikaTokens.space4),
          Text(
            'Searching for music…',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: MouzikaTokens.space1),
          Text(
            'This may take a moment.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  static Widget buildWelcomeState(
    BuildContext context,
    VoidCallback onStartSearching,
  ) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(MouzikaTokens.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _stateArtwork(context, Icons.graphic_eq_rounded, featured: true),
            const SizedBox(height: MouzikaTokens.space6),
            Text(
              'Mouzika, on your terms.',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontFamily: 'BarlowCondensed',
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: MouzikaTokens.space2),
            Text(
              'Find a track, press play, and keep the music close.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: MouzikaTokens.space6),
            MouzikaButton(
              label: 'Start searching',
              icon: Icons.search_rounded,
              onPressed: onStartSearching,
            ),
          ],
        ),
      ),
    );
  }

  static Widget _stateArtwork(
    BuildContext context,
    IconData icon, {
    bool featured = false,
  }) {
    final theme = Theme.of(context);
    final foreground =
        featured ? theme.colorScheme.onSecondary : theme.colorScheme.onSurface;
    final background =
        featured ? theme.colorScheme.secondary : theme.colorScheme.surface;
    return Container(
      width: 104,
      height: 104,
      decoration: BoxDecoration(
        color: background,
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
      child: Icon(icon, size: 48, color: foreground),
    );
  }
}
