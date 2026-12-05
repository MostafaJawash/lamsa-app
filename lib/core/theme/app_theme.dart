import 'package:flutter/material.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
import 'package:lamsa_app/core/theme/text_styles.dart';

abstract final class AppTheme {
  static ThemeData get light => _build(Brightness.light, LamsaColors.light);
  static ThemeData get dark => _build(Brightness.dark, LamsaColors.dark);

  static ThemeData _build(Brightness brightness, LamsaColors c) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: c.accent,
      onPrimary: c.accentInk,
      primaryContainer: c.accentSoft,
      onPrimaryContainer: c.accent,
      secondary: c.gold,
      onSecondary: c.bg,
      error: c.danger,
      onError: c.accentInk,
      surface: c.surface,
      onSurface: c.ink,
      onSurfaceVariant: c.muted,
      surfaceContainerHighest: c.surface2,
      outline: c.line,
      outlineVariant: c.line,
    );
    final textTheme = LamsaText.textTheme(c.ink);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.lg),
    );
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(Radii.lg),
      borderSide: BorderSide(color: color),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      textTheme: textTheme,
      // Scaffolds are transparent: the app's one [AppBackdrop] (the solid
      // `page` colour plus the scattered pattern) shows through every screen,
      // so no screen paints or repeats the pattern itself.
      scaffoldBackgroundColor: Colors.transparent,
      extensions: [c],
      // The same surface as the bottom nav bar, one step off the page behind
      // it. (The home screen opts out and keeps the plain `surface` bar.)
      appBarTheme: AppBarTheme(
        backgroundColor: c.surface2,
        foregroundColor: c.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.xl),
          side: BorderSide(color: c.line),
        ),
      ),
      // The bar sits on `surface2`, one step off the page (white in light,
      // bg in dark), so it never blends into the body. The selected pill is
      // white in light (surface) and accentSoft in dark.
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.surface2,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: brightness == Brightness.light
            ? c.surface
            : c.accentSoft,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? c.accent : c.muted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => textTheme.labelMedium!.copyWith(
            color: states.contains(WidgetState.selected) ? c.accent : c.muted,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(color: c.line, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(Spacing.controlHeight),
          shape: shape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(Spacing.controlHeight),
          shape: shape,
          side: BorderSide(color: c.line),
          foregroundColor: c.ink,
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.md,
        ),
        border: border(c.line),
        enabledBorder: border(c.line),
        focusedBorder: border(c.accent),
        errorBorder: border(c.danger),
        focusedErrorBorder: border(c.danger),
      ),
    );
  }
}
