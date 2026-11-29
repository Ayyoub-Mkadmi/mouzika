import 'package:flutter/material.dart';

import 'mouzika_tokens.dart';

abstract final class MouzikaTheme {
  static ThemeData light() => _build(dark: false);

  static ThemeData dark() => _build(dark: true);

  static ThemeData _build({required bool dark}) {
    final ink = dark ? MouzikaTokens.darkInk : MouzikaTokens.ink;
    final muted = dark ? MouzikaTokens.darkMutedInk : MouzikaTokens.mutedInk;
    final canvas = dark ? MouzikaTokens.darkCanvas : MouzikaTokens.canvas;
    final surface = dark ? MouzikaTokens.darkSurface : MouzikaTokens.surface;
    final accent = dark ? MouzikaTokens.darkViolet : MouzikaTokens.violet;
    final secondary = dark ? MouzikaTokens.darkAcid : MouzikaTokens.acid;
    final danger = dark ? MouzikaTokens.darkDanger : MouzikaTokens.danger;
    final scheme = ColorScheme(
      brightness: dark ? Brightness.dark : Brightness.light,
      primary: accent,
      onPrimary: Colors.white,
      secondary: secondary,
      onSecondary: ink,
      error: danger,
      onError: dark ? MouzikaTokens.ink : Colors.white,
      surface: surface,
      onSurface: ink,
      surfaceContainerHighest:
          dark ? MouzikaTokens.darkElevated : const Color(0xFFECE6DB),
      onSurfaceVariant: muted,
      outline: dark ? MouzikaTokens.darkMutedInk : const Color(0xFF827B83),
      outlineVariant: dark ? const Color(0xFF4A454F) : const Color(0xFFBEB7AD),
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: ink,
      onInverseSurface: canvas,
      inversePrimary: dark ? MouzikaTokens.violet : MouzikaTokens.darkViolet,
      surfaceTint: accent,
    );

    final shape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(
        Radius.circular(MouzikaTokens.cornerSmall),
      ),
      side: BorderSide(width: MouzikaTokens.border),
    );
    final focusBorder = OutlineInputBorder(
      borderRadius: const BorderRadius.all(
        Radius.circular(MouzikaTokens.cornerSmall),
      ),
      borderSide: BorderSide(color: ink, width: MouzikaTokens.borderEmphasis),
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      primaryColor: accent,
      scaffoldBackgroundColor: canvas,
      dividerColor: scheme.outlineVariant,
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: ink,
          fontSize: 24,
          height: 1.12,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          fontFamily: 'BarlowCondensed',
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, MouzikaTokens.controlTarget),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          elevation: 0,
          shape: shape,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          minimumSize: const Size(48, MouzikaTokens.controlTarget),
          side: BorderSide(color: ink, width: MouzikaTokens.border),
          shape: shape,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          minimumSize: const Size(48, MouzikaTokens.controlTarget),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: TextStyle(color: muted),
        labelStyle: TextStyle(color: muted),
        border: OutlineInputBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(MouzikaTokens.cornerSmall),
          ),
          borderSide: BorderSide(color: ink, width: MouzikaTokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(MouzikaTokens.cornerSmall),
          ),
          borderSide: BorderSide(
            color: scheme.outline,
            width: MouzikaTokens.border,
          ),
        ),
        focusedBorder: focusBorder,
        errorBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(MouzikaTokens.cornerSmall),
          ),
          borderSide: BorderSide(color: danger, width: MouzikaTokens.border),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(MouzikaTokens.cornerSmall),
          ),
          borderSide: BorderSide(
            color: danger,
            width: MouzikaTokens.borderEmphasis,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: secondary,
        foregroundColor: ink,
        shape: shape,
        elevation: 0,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: scheme.outlineVariant,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: scheme.outlineVariant,
        thumbColor: accent,
        overlayColor: accent.withAlpha(32),
        trackHeight: 4,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(width: MouzikaTokens.border),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: ink,
        contentTextStyle: TextStyle(color: canvas),
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(width: MouzikaTokens.border),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: ink,
          minimumSize: const Size(
            MouzikaTokens.controlTarget,
            MouzikaTokens.controlTarget,
          ),
          tapTargetSize: MaterialTapTargetSize.padded,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: ink),
        textStyle: TextStyle(color: canvas, fontSize: 12),
      ),
    );

    final textTheme = base.textTheme.apply(
      bodyColor: ink,
      displayColor: ink,
      fontFamily: 'DmSans',
    );
    return base.copyWith(textTheme: textTheme);
  }
}
