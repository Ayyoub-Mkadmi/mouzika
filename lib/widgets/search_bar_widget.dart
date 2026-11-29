import 'package:flutter/material.dart';

import '../theme/mouzika_tokens.dart';

class SearchBarWidget extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final Function(String) onSubmitted;
  final Function(String) onChanged;
  final VoidCallback onSearchPressed;

  const SearchBarWidget({
    super.key,
    required this.controller,
    this.focusNode,
    required this.onSubmitted,
    required this.onChanged,
    required this.onSearchPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MouzikaTokens.space4,
        MouzikaTokens.space2,
        MouzikaTokens.space4,
        MouzikaTokens.space2,
      ),
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border.all(color: ink, width: MouzikaTokens.border),
          boxShadow: [
            BoxShadow(
              color: ink,
              offset: const Offset(
                MouzikaTokens.shadowOffset,
                MouzikaTokens.shadowOffset,
              ),
            ),
          ],
        ),
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            return Row(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MouzikaTokens.space3,
                  ),
                  child: Icon(Icons.search_rounded, color: ink),
                ),
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    onSubmitted: onSubmitted,
                    onChanged: onChanged,
                    textInputAction: TextInputAction.search,
                    style: theme.textTheme.bodyLarge?.copyWith(color: ink),
                    decoration: const InputDecoration(
                      hintText: 'Search songs, artists, or albums',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                ),
                if (value.text.isNotEmpty)
                  IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
                IconButton(
                  tooltip: 'Search',
                  onPressed: onSearchPressed,
                  style: IconButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                    foregroundColor: theme.colorScheme.onPrimary,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                    minimumSize: const Size(
                      MouzikaTokens.controlTarget,
                      MouzikaTokens.controlTarget,
                    ),
                  ),
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
