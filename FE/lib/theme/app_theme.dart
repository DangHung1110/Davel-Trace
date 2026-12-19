import 'package:flutter/material.dart';

import 'mvp2_map_tokens.dart';
import 'mvp3_tokens.dart';

export 'mvp2_map_tokens.dart';
export 'mvp3_tokens.dart';
export 'theme_controller.dart';

/// Semantic color aliases mapped to MVP 3 Light (Tone A — Cát sáng) tokens.
/// New/refactored UI widgets should read `context.mvp3` so Light & Dark
/// themes switch seamlessly.
abstract final class AppColors {
  static const primary = Mvp3Primitives.accentLight;
  static const primaryDark = Mvp3Primitives.inkLight;
  static const primaryBright = Mvp3Primitives.forestLight;
  static const secondary = Mvp3Primitives.t1FgLight;
  static const secondarySoft = Mvp3Primitives.t1BgLight;
  static const accent = Mvp3Primitives.accentLight;
  static const tertiary = Mvp3Primitives.oceanLight;
  static const tertiarySoft = Mvp3Primitives.t2BgLight;

  static const canvas = Mvp3Primitives.groundLight;
  static const surface = Mvp3Primitives.paperLight;
  static const surfaceLow = Mvp3Primitives.groundLight;
  static const surfaceHigh = Mvp3Primitives.lineLight;
  static const sand = Mvp3Primitives.softLight;

  static const ink = Mvp3Primitives.inkLight;
  static const muted = Mvp3Primitives.mutedLight;
  static const subtle = Mvp3Primitives.mutedLight;
  static const outline = Mvp3Primitives.lineLight;
  static const outlineStrong = Mvp3Primitives.lineLight;

  static const success = Mvp3Primitives.accentLight;
  static const successSoft = Mvp3Primitives.softLight;
  static const warning = Mvp3Primitives.t3FgLight;
  static const warningSoft = Mvp3Primitives.t3BgLight;
  static const error = Mvp3Primitives.errorLight;
  static const errorSoft = Mvp3Primitives.errorSoftLight;

  // Compatibility aliases used across map, demo data, and legacy widgets.
  static const navy = ink;
  static const blue = tertiary;
  static const deepBlue = primary;
  static const sky = sand;
  static const softSurface = surfaceLow;
  static const coral = secondary;
  static const amber = warning;
}

abstract final class AppTheme {
  static const tabularFigures = [FontFeature.tabularFigures()];

  static TextStyle numeric(TextStyle? base) =>
      (base ?? const TextStyle()).copyWith(fontFeatures: tabularFigures);

  static ThemeData get light => _build(Mvp3Tokens.light);
  static ThemeData get dark => _build(Mvp3Tokens.dark);

  static ThemeData _build(Mvp3Tokens t) {
    final isDark = t.isDark;
    final m2 = isDark ? Mvp2MapTokens.dark : Mvp2MapTokens.light;
    final colorScheme = ColorScheme(
      brightness: t.brightness,
      primary: t.accent,
      onPrimary: t.onAccent,
      primaryContainer: t.soft,
      onPrimaryContainer: t.accent,
      secondary: t.ocean,
      onSecondary: t.onAccent,
      secondaryContainer: t.toneAt(2).background,
      onSecondaryContainer: t.toneAt(2).foreground,
      tertiary: t.forest,
      onTertiary: t.onForest,
      tertiaryContainer: t.forestSoft,
      onTertiaryContainer: t.forestText,
      error: t.error,
      onError: isDark ? Mvp3Primitives.groundDark : Colors.white,
      errorContainer: t.errorSoft,
      onErrorContainer: t.error,
      surface: t.paper,
      onSurface: t.ink,
      onSurfaceVariant: t.muted,
      outline: t.line,
      outlineVariant: t.line,
      shadow: isDark ? Colors.black : const Color(0x1F102C3A),
      scrim: const Color(0xB8061912),
      inverseSurface: t.ink,
      onInverseSurface: t.paper,
      inversePrimary: isDark ? Mvp3Primitives.accentLight : Mvp3Primitives.accentDark,
      surfaceContainerLowest: t.paper,
      surfaceContainerLow: t.ground,
      surfaceContainer: t.ground,
      surfaceContainerHigh: t.line,
      surfaceContainerHighest: t.line,
    );

    final baseTextTheme = TextTheme(
      displaySmall: TextStyle(
        color: t.ink,
        fontSize: 34,
        height: 1.12,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.0,
        fontFeatures: tabularFigures,
      ),
      headlineMedium: TextStyle(
        color: t.ink,
        fontSize: 27,
        height: 1.22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.75,
      ),
      headlineSmall: TextStyle(
        color: t.ink,
        fontSize: 23,
        height: 1.26,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.75,
      ),
      titleLarge: TextStyle(
        color: t.ink,
        fontSize: 20,
        height: 1.3,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.55,
      ),
      titleMedium: TextStyle(
        color: t.ink,
        fontSize: 17,
        height: 1.32,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.55,
      ),
      titleSmall: TextStyle(
        color: t.ink,
        fontSize: 16,
        height: 1.35,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
      ),
      bodyLarge: TextStyle(
        color: t.ink,
        fontSize: 15,
        height: 1.5,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.2,
      ),
      bodyMedium: TextStyle(
        color: t.muted,
        fontSize: 14,
        height: 1.48,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.2,
      ),
      bodySmall: TextStyle(
        color: t.muted,
        fontSize: 13,
        height: 1.42,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.15,
      ),
      labelLarge: TextStyle(
        color: t.ink,
        fontSize: 15,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      labelMedium: TextStyle(
        color: t.muted,
        fontSize: 12.5,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
      ),
      labelSmall: TextStyle(
        color: t.muted,
        fontSize: 11,
        height: 1.2,
        fontWeight: FontWeight.w600,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: t.brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: t.paper,
      fontFamily: 'Be Vietnam Pro',
      splashFactory: InkSparkle.splashFactory,
      extensions: [t, m2],
      appBarTheme: AppBarTheme(
        backgroundColor: t.paper,
        foregroundColor: t.ink,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleSpacing: 4,
        shape: Border(bottom: BorderSide(color: t.line)),
        titleTextStyle: TextStyle(
          fontFamily: 'Be Vietnam Pro',
          color: t.ink,
          fontSize: 23,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.75,
        ),
        iconTheme: IconThemeData(color: t.ink, size: 22),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.paper,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(Mvp3Radii.sheet),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: isDark ? Colors.black54 : const Color(0x1F102C3A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Mvp3Radii.lg),
        ),
        titleTextStyle: TextStyle(
          fontFamily: 'Be Vietnam Pro',
          color: t.ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        contentTextStyle: TextStyle(
          fontFamily: 'Be Vietnam Pro',
          color: t.muted,
          fontSize: 14,
          height: 1.5,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: t.ink,
        contentTextStyle: TextStyle(
          fontFamily: 'Be Vietnam Pro',
          color: t.paper,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Mvp3Radii.field),
        ),
        elevation: 4,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: t.accent,
        selectionColor: t.soft,
        selectionHandleColor: t.accent,
      ),
      textTheme: baseTextTheme,
      listTileTheme: ListTileThemeData(
        iconColor: t.accent,
        textColor: t.ink,
        titleTextStyle: TextStyle(
          fontFamily: 'Be Vietnam Pro',
          color: t.ink,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          height: 1.3,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: 'Be Vietnam Pro',
          color: t.muted,
          fontSize: 13,
          fontWeight: FontWeight.w400,
          height: 1.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: m2.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Mvp3Radii.md),
          side: BorderSide(color: m2.borderTactile, width: 1.5),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: m2.surfaceMuted,
        hintStyle: TextStyle(color: m2.inkSubtle, fontSize: 14),
        labelStyle: TextStyle(
          color: m2.inkMuted,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        floatingLabelStyle: TextStyle(
          color: t.accent,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        prefixIconColor: m2.inkMuted,
        suffixIconColor: m2.inkMuted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Mvp3Radii.field),
          borderSide: BorderSide(color: m2.borderTactile, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Mvp3Radii.field),
          borderSide: BorderSide(color: m2.border, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Mvp3Radii.field),
          borderSide: BorderSide(color: m2.borderTactile, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Mvp3Radii.field),
          borderSide: BorderSide(color: t.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Mvp3Radii.field),
          borderSide: BorderSide(color: t.error, width: 2),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        elevation: 0,
        backgroundColor: t.paper,
        surfaceTintColor: Colors.transparent,
        indicatorColor: t.soft,
        indicatorShape: const StadiumBorder(),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected) ? t.accent : t.muted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: 'Be Vietnam Pro',
            color: states.contains(WidgetState.selected) ? t.accent : t.muted,
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w600,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, Mvp3Spacing.actionMinHeight),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          elevation: 0,
          backgroundColor: m2.primary,
          foregroundColor: m2.primaryInk,
          disabledBackgroundColor: m2.surfaceMuted,
          disabledForegroundColor: m2.inkSubtle,
          side: BorderSide(color: m2.borderTactile, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Mvp3Radii.pill),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Be Vietnam Pro',
            fontWeight: FontWeight.w700,
            fontSize: 15,
            letterSpacing: -0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, Mvp3Spacing.actionMinHeight),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          backgroundColor: m2.surface,
          foregroundColor: m2.ink,
          side: BorderSide(color: m2.borderTactile, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Mvp3Radii.pill),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Be Vietnam Pro',
            fontWeight: FontWeight.w700,
            fontSize: 15,
            letterSpacing: -0.2,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 42),
          foregroundColor: t.accent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Mvp3Radii.sm),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Be Vietnam Pro',
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: t.ground,
        selectedColor: t.soft,
        checkmarkColor: t.accent,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Mvp3Radii.lg),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        labelStyle: TextStyle(
          fontFamily: 'Be Vietnam Pro',
          color: t.muted,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: 'Be Vietnam Pro',
          color: t.accent,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: t.line,
        thickness: 1,
        space: 1,
      ),
      dividerColor: t.line,
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: t.accent,
        linearTrackColor: t.trackBackground,
      ),
    );
  }
}
