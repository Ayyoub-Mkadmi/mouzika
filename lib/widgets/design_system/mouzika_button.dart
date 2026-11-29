import 'package:flutter/material.dart';

import '../../theme/mouzika_tokens.dart';

enum MouzikaButtonVariant { primary, secondary, destructive }

class MouzikaButton extends StatelessWidget {
  const MouzikaButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = MouzikaButtonVariant.primary,
    this.icon,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final MouzikaButtonVariant variant;
  final IconData? icon;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !isLoading;
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isLoading)
          const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else if (icon != null)
          Icon(icon, size: 18),
        if (isLoading || icon != null) const SizedBox(width: 8),
        Flexible(
          child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
      ],
    );

    if (variant == MouzikaButtonVariant.secondary) {
      return OutlinedButton(
        onPressed: enabled ? onPressed : null,
        child: child,
      );
    }

    final isDestructive = variant == MouzikaButtonVariant.destructive;
    return FilledButton(
      onPressed: enabled ? onPressed : null,
      style: FilledButton.styleFrom(
        backgroundColor:
            isDestructive ? Theme.of(context).colorScheme.error : null,
        foregroundColor:
            isDestructive ? Theme.of(context).colorScheme.onError : null,
        minimumSize: const Size(48, MouzikaTokens.controlTarget),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(width: MouzikaTokens.border),
        ),
      ),
      child: child,
    );
  }
}
