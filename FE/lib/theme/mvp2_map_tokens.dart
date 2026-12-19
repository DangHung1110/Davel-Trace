import 'package:flutter/material.dart';

/// Named MVP 2 ("Forest Tactile Map-First") map token layer extracted from
/// FE_preview/board-mvp2.css (Light + Dark).
///
/// Used exclusively for F1 Map & Route screens while all other screens use
/// [Mvp3Tokens]. Registered as a [ThemeExtension] alongside [Mvp3Tokens].
@immutable
class Mvp2MapTokens extends ThemeExtension<Mvp2MapTokens> {
  const Mvp2MapTokens({
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.surfaceMuted,
    required this.ink,
    required this.inkMuted,
    required this.inkSubtle,
    required this.border,
    required this.borderTactile,
    required this.primary,
    required this.primaryHover,
    required this.primarySoft,
    required this.primaryInk,
    required this.poiBeach,
    required this.poiFood,
    required this.poiCheckin,
    required this.poiCulture,
    required this.danger,
    required this.dangerSoft,
    required this.routeHalo,
    required this.tactileShadowColor,
    required this.cardShadow,
  });

  final Brightness brightness;
  final Color bg;
  final Color surface;
  final Color surfaceMuted;
  final Color ink;
  final Color inkMuted;
  final Color inkSubtle;
  final Color border;
  final Color borderTactile;
  final Color primary;
  final Color primaryHover;
  final Color primarySoft;
  final Color primaryInk;
  final Color poiBeach;
  final Color poiFood;
  final Color poiCheckin;
  final Color poiCulture;
  final Color danger;
  final Color dangerSoft;
  final Color routeHalo;
  final Color tactileShadowColor;
  final List<BoxShadow> cardShadow;

  bool get isDark => brightness == Brightness.dark;

  List<BoxShadow> get tactileShadow => [
    BoxShadow(
      color: tactileShadowColor,
      offset: const Offset(0, 2),
      blurRadius: 0,
    ),
  ];

  static const double rSm = 8;
  static const double rMd = 12;
  static const double rLg = 18;
  static const double rPill = 999;

  /// Monospace-styled tabular numerals for map times, distances, prices.
  static TextStyle mono(TextStyle? base) => (base ?? const TextStyle()).copyWith(
    fontFamily: 'monospace',
    fontFamilyFallback: const ['JetBrains Mono', 'Consolas', 'Be Vietnam Pro'],
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  Color poiColorForCategory(String category) {
    final c = category.toLowerCase();
    if (c.contains('food') || c.contains('ẩm') || c.contains('eat') || c.contains('cafe')) {
      return poiFood;
    }
    if (c.contains('beach') || c.contains('biển') || c.contains('nature') || c.contains('park')) {
      return poiBeach;
    }
    if (c.contains('culture') || c.contains('văn') || c.contains('museum') || c.contains('temple')) {
      return poiCulture;
    }
    return poiCheckin;
  }

  static const light = Mvp2MapTokens(
    brightness: Brightness.light,
    bg: Color(0xFFF6F5F0),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF2F1EB),
    ink: Color(0xFF18181B),
    inkMuted: Color(0xFF52525B),
    inkSubtle: Color(0xFF71717A),
    border: Color(0xFFE4E4E0),
    borderTactile: Color(0xFF18181B),
    primary: Color(0xFF009966),
    primaryHover: Color(0xFF007A52),
    primarySoft: Color(0xFFE6F7F0),
    primaryInk: Color(0xFFFFFFFF),
    poiBeach: Color(0xFF009966),
    poiFood: Color(0xFFD97706),
    poiCheckin: Color(0xFF2563EB),
    poiCulture: Color(0xFFBE185D),
    danger: Color(0xFFDC2626),
    dangerSoft: Color(0xFFFEF2F2),
    routeHalo: Color(0xFFFFFFFF),
    tactileShadowColor: Color(0xFF18181B),
    cardShadow: [
      BoxShadow(color: Color(0x1018181B), blurRadius: 20, offset: Offset(0, 6)),
    ],
  );

  static const dark = Mvp2MapTokens(
    brightness: Brightness.dark,
    bg: Color(0xFF0F1412),
    surface: Color(0xFF171E1B),
    surfaceMuted: Color(0xFF1F2925),
    ink: Color(0xFFF2F6F4),
    inkMuted: Color(0xFFA1B0A9),
    inkSubtle: Color(0xFF75877F),
    border: Color(0xFF2A3630),
    borderTactile: Color(0xFF455950),
    primary: Color(0xFF10B981),
    primaryHover: Color(0xFF059669),
    primarySoft: Color(0x2910B981),
    primaryInk: Color(0xFF042F2E),
    poiBeach: Color(0xFF10B981),
    poiFood: Color(0xFFF59E0B),
    poiCheckin: Color(0xFF60A5FA),
    poiCulture: Color(0xFFF472B6),
    danger: Color(0xFFF87171),
    dangerSoft: Color(0x24F87171),
    routeHalo: Color(0xFF171E1B),
    tactileShadowColor: Color(0xFF050807),
    cardShadow: [
      BoxShadow(color: Color(0x66000000), blurRadius: 28, offset: Offset(0, 10)),
    ],
  );

  @override
  Mvp2MapTokens copyWith({
    Brightness? brightness,
    Color? bg,
    Color? surface,
    Color? surfaceMuted,
    Color? ink,
    Color? inkMuted,
    Color? inkSubtle,
    Color? border,
    Color? borderTactile,
    Color? primary,
    Color? primaryHover,
    Color? primarySoft,
    Color? primaryInk,
    Color? poiBeach,
    Color? poiFood,
    Color? poiCheckin,
    Color? poiCulture,
    Color? danger,
    Color? dangerSoft,
    Color? routeHalo,
    Color? tactileShadowColor,
    List<BoxShadow>? cardShadow,
  }) => Mvp2MapTokens(
    brightness: brightness ?? this.brightness,
    bg: bg ?? this.bg,
    surface: surface ?? this.surface,
    surfaceMuted: surfaceMuted ?? this.surfaceMuted,
    ink: ink ?? this.ink,
    inkMuted: inkMuted ?? this.inkMuted,
    inkSubtle: inkSubtle ?? this.inkSubtle,
    border: border ?? this.border,
    borderTactile: borderTactile ?? this.borderTactile,
    primary: primary ?? this.primary,
    primaryHover: primaryHover ?? this.primaryHover,
    primarySoft: primarySoft ?? this.primarySoft,
    primaryInk: primaryInk ?? this.primaryInk,
    poiBeach: poiBeach ?? this.poiBeach,
    poiFood: poiFood ?? this.poiFood,
    poiCheckin: poiCheckin ?? this.poiCheckin,
    poiCulture: poiCulture ?? this.poiCulture,
    danger: danger ?? this.danger,
    dangerSoft: dangerSoft ?? this.dangerSoft,
    routeHalo: routeHalo ?? this.routeHalo,
    tactileShadowColor: tactileShadowColor ?? this.tactileShadowColor,
    cardShadow: cardShadow ?? this.cardShadow,
  );

  @override
  Mvp2MapTokens lerp(ThemeExtension<Mvp2MapTokens>? other, double t) {
    if (other is! Mvp2MapTokens) return this;
    return Mvp2MapTokens(
      brightness: t < 0.5 ? brightness : other.brightness,
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      inkSubtle: Color.lerp(inkSubtle, other.inkSubtle, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderTactile: Color.lerp(borderTactile, other.borderTactile, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryHover: Color.lerp(primaryHover, other.primaryHover, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      primaryInk: Color.lerp(primaryInk, other.primaryInk, t)!,
      poiBeach: Color.lerp(poiBeach, other.poiBeach, t)!,
      poiFood: Color.lerp(poiFood, other.poiFood, t)!,
      poiCheckin: Color.lerp(poiCheckin, other.poiCheckin, t)!,
      poiCulture: Color.lerp(poiCulture, other.poiCulture, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
      routeHalo: Color.lerp(routeHalo, other.routeHalo, t)!,
      tactileShadowColor: Color.lerp(tactileShadowColor, other.tactileShadowColor, t)!,
      cardShadow: t < 0.5 ? cardShadow : other.cardShadow,
    );
  }
}

extension Mvp2MapThemeContext on BuildContext {
  Mvp2MapTokens get mvp2Map =>
      Theme.of(this).extension<Mvp2MapTokens>() ?? Mvp2MapTokens.light;
}
