import 'package:flutter/material.dart';

import '../../theme/mouzika_tokens.dart';

enum MouzikaCardVariant { flat, raised, featured }

class MouzikaCard extends StatefulWidget {
  const MouzikaCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(MouzikaTokens.space4),
    this.variant = MouzikaCardVariant.flat,
    this.margin,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final MouzikaCardVariant variant;

  @override
  State<MouzikaCard> createState() => _MouzikaCardState();
}

class _MouzikaCardState extends State<MouzikaCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final featured = widget.variant == MouzikaCardVariant.featured;
    final raised = widget.variant != MouzikaCardVariant.flat;
    final borderColor =
        featured ? theme.colorScheme.primary : theme.colorScheme.onSurface;

    return AnimatedContainer(
      duration: MouzikaTokens.pressDuration,
      margin: widget.margin,
      transform: Matrix4.translationValues(
        _pressed && widget.onTap != null ? 2 : 0,
        _pressed && widget.onTap != null ? 2 : 0,
        0,
      ),
      decoration: BoxDecoration(
        color:
            featured ? theme.colorScheme.secondary : theme.colorScheme.surface,
        border: Border.all(
          color: borderColor,
          width: featured ? MouzikaTokens.borderEmphasis : MouzikaTokens.border,
        ),
        boxShadow:
            raised && !_pressed
                ? [
                  BoxShadow(
                    color: theme.colorScheme.onSurface,
                    offset: Offset(
                      _pressed ? 0 : MouzikaTokens.shadowOffset,
                      _pressed ? 0 : MouzikaTokens.shadowOffset,
                    ),
                  ),
                ]
                : const [],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onHighlightChanged: (value) {
            if (_pressed != value) setState(() => _pressed = value);
          },
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      ),
    );
  }
}
