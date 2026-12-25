import 'package:flutter/material.dart';

/// Three-layer MVP 3 Design Token System extracted from:
/// - FE_preview/board.css
/// - FE_preview/mvp3/ui.css (Tone A = Sand/Light, Tone B = Bay/Dark)
/// - FE_preview/mvp3/map.css (Forest Tactile map dock & HUD)
/// - FE_preview/mvp3/symbols.js (POI pin category palette)
///
/// Layer 1: Primitive palette, typography scale, spacing, radii, breakpoints.
/// Layer 2: Semantic tokens via [Mvp3Tokens] ThemeExtension (light + dark).
/// Layer 3: Component tokens (buttons, search bar, dock, HUD, rows, timeline, budget, vote).

abstract final class Mvp3Primitives {
  // Light — Tone A (Cát sáng / Sand)
  static const inkLight = Color(0xFF102C3A);
  static const mutedLight = Color(0xFF516772);
  static const groundLight = Color(0xFFF1F5F6);
  static const paperLight = Color(0xFFFFFFFF);
  static const lineLight = Color(0xFFDCE6E9);
  static const accentLight = Color(0xFF006954);
  static const accentHoverLight = Color(0xFF005745);
  static const softLight = Color(0xFFD8F3E8);
  static const waterLight = Color(0xFFB9DEEF);
  static const dotsLight = Color(0xFFD6E0E3);
  static const errorLight = Color(0xFFB03621);
  static const errorSoftLight = Color(0xFFFDECE8);
  static const oceanLight = Color(0xFF0B577A);

  // Dark — Tone B (Xanh vịnh / Bay)
  static const inkDark = Color(0xFFEFF7F9);
  static const mutedDark = Color(0xFFB0C2CA);
  static const groundDark = Color(0xFF101C23);
  static const paperDark = Color(0xFF192A33);
  static const lineDark = Color(0xFF334A54);
  static const accentDark = Color(0xFF8EE6C6);
  static const accentHoverDark = Color(0xFF6DD9B4);
  static const softDark = Color(0xFF20463F);
  static const waterDark = Color(0xFF0C2737);
  static const dotsDark = Color(0xFF293941);
  static const errorDark = Color(0xFFFFA18E);
  static const errorSoftDark = Color(0xFF3B1F1B);
  static const oceanDark = Color(0xFF96D1EE);

  // Forest Tactile Map Dock & HUD (page-0 / map.css)
  static const forestStrokeLight = Color(0xFF18181B);
  static const forestLight = Color(0xFF009966);
  static const forestTextLight = Color(0xFF00734D);
  static const forestSurfaceLight = Color(0xFFFFFFFF);
  static const onForestLight = Color(0xFFFFFFFF);
  static const forestMutedLight = Color(0xFF52525B);
  static const forestEdgeLight = Color(0xFFE4E4E0);
  static const forestSoftLight = Color(0xFFE6F7F0);

  static const forestStrokeDark = Color(0xFF060E10);
  static const forestDark = Color(0xFF34D8A3);
  static const forestTextDark = Color(0xFF62EBBD);
  static const forestSurfaceDark = Color(0xFF162323);
  static const onForestDark = Color(0xFF062C21);
  static const forestMutedDark = Color(0xFFB4C7C5);
  static const forestEdgeDark = Color(0xFF344D4C);
  static const forestSoftDark = Color(0xFF1D443A);

  // Badge Tones (.t0 .. .t3)
  static const t0BgLight = Color(0xFFD9F2E6);
  static const t0FgLight = Color(0xFF106653);
  static const t1BgLight = Color(0xFFFFE6CE);
  static const t1FgLight = Color(0xFF994816);
  static const t2BgLight = Color(0xFFDCF0FB);
  static const t2FgLight = Color(0xFF206081);
  static const t3BgLight = Color(0xFFF8EFBE);
  static const t3FgLight = Color(0xFF795215);

  static const t0BgDark = Color(0xFF1D443A);
  static const t0FgDark = Color(0xFF8EE6C6);
  static const t1BgDark = Color(0xFF3D2817);
  static const t1FgDark = Color(0xFFF7B983);
  static const t2BgDark = Color(0xFF1A3544);
  static const t2FgDark = Color(0xFF96D1EE);
  static const t3BgDark = Color(0xFF3A3319);
  static const t3FgDark = Color(0xFFECD476);

  // Expense category breakdown colors (.c0 .. .c3)
  static const catFood = Color(0xFF218670);
  static const catStay = Color(0xFFF3AD74);
  static const catTransport = Color(0xFF74B4D5);
  static const catTicket = Color(0xFFE8CE69);

  // POI symbol pin colors (symbols.js)
  static const pinCafe = Color(0xFF955026);
  static const pinRestaurant = Color(0xFFCE5D0C);
  static const pinHotel = Color(0xFF4058BC);
  static const pinHospital = Color(0xFFDA344B);
  static const pinParking = Color(0xFF1563CE);
  static const pinPark = Color(0xFF208751);
  static const pinMuseum = Color(0xFFB42269);
  static const pinMarket = Color(0xFFC75807);
  static const pinChurch = Color(0xFFAA336C);
  static const pinBridge = Color(0xFF2262CF);
  static const pinBeach = Color(0xFF00876A);
  static const pinRain = Color(0xFF2175AA);

  // Timeline dashed connector (#89b6ae)
  static const timelineConnectorLight = Color(0xFF89B6AE);
  static const timelineConnectorDark = Color(0xFF4B7C74);

  // Trip cover fallback & scrim (#467982 / #082130dd)
  static const coverFallback = Color(0xFF467982);
  static const coverScrimBottom = Color(0xDD082130);
  static const coverScrimMid = Color(0x55082130);
}

abstract final class Mvp3Spacing {
  static const double xxs = 4;
  static const double xs = 6;
  static const double sm = 8;
  static const double md = 12;
  static const double base = 16;
  static const double lg = 20;
  static const double xl = 22;
  static const double xxl = 28;

  // Layout geometry from board.css + mvp3/ui.css
  static const double phoneHorizontal = 20;
  static const double desktopPadding = 22;
  static const double desktopGap = 22;
  static const double desktopAsideWidth = 200;
  static const double desktopSectionWidth = 430;
  static const double desktopMapSectionWidth = 590;
  static const double maxContentWidth = 1440;

  // Component heights
  static const double actionMinHeight = 52;
  static const double rowMinHeight = 64;
  static const double stopMinHeight = 64;
  static const double searchHeight = 54;
  static const double mapDockHeight = 52;
  static const double standardNavHeight = 76;
  static const double voteOptionMinHeight = 45;
  static const double pageTitlePrimaryHeight = 66;
  static const double pageTitleSubHeight = 58;
  static const double tripCoverHeight = 166;
  static const double tripCoverGroupHeight = 144;
  static const double tripCoverDesktopHeight = 170;
}

abstract final class Mvp3Radii {
  static const double xs = 6;
  static const double sm = 12;
  static const double field = 15;
  static const double md = 18;
  static const double lg = 20;
  static const double budget = 22;
  static const double trip = 23;
  static const double panel = 24;
  static const double search = 30;
  static const double sheet = 32;
  static const double pill = 32;
  static const double full = 100;
}

abstract final class Mvp3Breakpoints {
  static const double phoneMax = 767;
  static const double tabletMax = 1023;
  static const double desktopMin = 960;

  static bool isDesktop(double width) => width >= desktopMin;
  static bool isTablet(double width) => width > phoneMax && width < desktopMin;
  static bool isPhone(double width) => width <= phoneMax;
}

@immutable
class Mvp3TonePair {
  const Mvp3TonePair({required this.background, required this.foreground});
  final Color background;
  final Color foreground;
}

@immutable
class Mvp3Tokens extends ThemeExtension<Mvp3Tokens> {
  const Mvp3Tokens({
    required this.brightness,
    required this.ink,
    required this.muted,
    required this.ground,
    required this.paper,
    required this.line,
    required this.accent,
    required this.accentHover,
    required this.soft,
    required this.water,
    required this.dots,
    required this.error,
    required this.errorSoft,
    required this.ocean,
    required this.forestStroke,
    required this.forest,
    required this.forestText,
    required this.forestSurface,
    required this.onForest,
    required this.forestMuted,
    required this.forestEdge,
    required this.forestSoft,
    required this.timelineConnector,
    required this.tones,
    required this.cardShadow,
    required this.dockShadow,
  });

  final Brightness brightness;
  final Color ink;
  final Color muted;
  final Color ground;
  final Color paper;
  final Color line;
  final Color accent;
  final Color accentHover;
  final Color soft;
  final Color water;
  final Color dots;
  final Color error;
  final Color errorSoft;
  final Color ocean;

  // Forest Tactile map dock & HUD tokens
  final Color forestStroke;
  final Color forest;
  final Color forestText;
  final Color forestSurface;
  final Color onForest;
  final Color forestMuted;
  final Color forestEdge;
  final Color forestSoft;

  final Color timelineConnector;
  final List<Mvp3TonePair> tones;
  final List<BoxShadow> cardShadow;
  final List<BoxShadow> dockShadow;

  bool get isDark => brightness == Brightness.dark;
  Color get onAccent => isDark ? Mvp3Primitives.groundDark : Mvp3Primitives.paperLight;
  Color get trackBackground => accent.withValues(alpha: isDark ? 0.24 : 0.22);

  Mvp3TonePair toneAt(int index) => tones[index % tones.length];

  List<BoxShadow> get forestTactileShadow => [
        BoxShadow(
          color: forestStroke,
          offset: const Offset(0, 2),
          blurRadius: 0,
        ),
      ];

  static const light = Mvp3Tokens(
    brightness: Brightness.light,
    ink: Mvp3Primitives.inkLight,
    muted: Mvp3Primitives.mutedLight,
    ground: Mvp3Primitives.groundLight,
    paper: Mvp3Primitives.paperLight,
    line: Mvp3Primitives.lineLight,
    accent: Mvp3Primitives.accentLight,
    accentHover: Mvp3Primitives.accentHoverLight,
    soft: Mvp3Primitives.softLight,
    water: Mvp3Primitives.waterLight,
    dots: Mvp3Primitives.dotsLight,
    error: Mvp3Primitives.errorLight,
    errorSoft: Mvp3Primitives.errorSoftLight,
    ocean: Mvp3Primitives.oceanLight,
    forestStroke: Mvp3Primitives.forestStrokeLight,
    forest: Mvp3Primitives.forestLight,
    forestText: Mvp3Primitives.forestTextLight,
    forestSurface: Mvp3Primitives.forestSurfaceLight,
    onForest: Mvp3Primitives.onForestLight,
    forestMuted: Mvp3Primitives.forestMutedLight,
    forestEdge: Mvp3Primitives.forestEdgeLight,
    forestSoft: Mvp3Primitives.forestSoftLight,
    timelineConnector: Mvp3Primitives.timelineConnectorLight,
    tones: [
      Mvp3TonePair(background: Mvp3Primitives.t0BgLight, foreground: Mvp3Primitives.t0FgLight),
      Mvp3TonePair(background: Mvp3Primitives.t1BgLight, foreground: Mvp3Primitives.t1FgLight),
      Mvp3TonePair(background: Mvp3Primitives.t2BgLight, foreground: Mvp3Primitives.t2FgLight),
      Mvp3TonePair(background: Mvp3Primitives.t3BgLight, foreground: Mvp3Primitives.t3FgLight),
    ],
    cardShadow: [
      BoxShadow(color: Color(0x0D19372C), blurRadius: 18, offset: Offset(0, 6)),
      BoxShadow(color: Color(0x1219372C), blurRadius: 3, offset: Offset(0, 1)),
    ],
    dockShadow: [
      BoxShadow(color: Color(0x2418181B), blurRadius: 20, offset: Offset(0, 6)),
    ],
  );

  static const dark = Mvp3Tokens(
    brightness: Brightness.dark,
    ink: Mvp3Primitives.inkDark,
    muted: Mvp3Primitives.mutedDark,
    ground: Mvp3Primitives.groundDark,
    paper: Mvp3Primitives.paperDark,
    line: Mvp3Primitives.lineDark,
    accent: Mvp3Primitives.accentDark,
    accentHover: Mvp3Primitives.accentHoverDark,
    soft: Mvp3Primitives.softDark,
    water: Mvp3Primitives.waterDark,
    dots: Mvp3Primitives.dotsDark,
    error: Mvp3Primitives.errorDark,
    errorSoft: Mvp3Primitives.errorSoftDark,
    ocean: Mvp3Primitives.oceanDark,
    forestStroke: Mvp3Primitives.forestStrokeDark,
    forest: Mvp3Primitives.forestDark,
    forestText: Mvp3Primitives.forestTextDark,
    forestSurface: Mvp3Primitives.forestSurfaceDark,
    onForest: Mvp3Primitives.onForestDark,
    forestMuted: Mvp3Primitives.forestMutedDark,
    forestEdge: Mvp3Primitives.forestEdgeDark,
    forestSoft: Mvp3Primitives.forestSoftDark,
    timelineConnector: Mvp3Primitives.timelineConnectorDark,
    tones: [
      Mvp3TonePair(background: Mvp3Primitives.t0BgDark, foreground: Mvp3Primitives.t0FgDark),
      Mvp3TonePair(background: Mvp3Primitives.t1BgDark, foreground: Mvp3Primitives.t1FgDark),
      Mvp3TonePair(background: Mvp3Primitives.t2BgDark, foreground: Mvp3Primitives.t2FgDark),
      Mvp3TonePair(background: Mvp3Primitives.t3BgDark, foreground: Mvp3Primitives.t3FgDark),
    ],
    cardShadow: [
      BoxShadow(color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 8)),
    ],
    dockShadow: [
      BoxShadow(color: Color(0x52060E10), blurRadius: 20, offset: Offset(0, 6)),
    ],
  );

  @override
  Mvp3Tokens copyWith({
    Brightness? brightness,
    Color? ink,
    Color? muted,
    Color? ground,
    Color? paper,
    Color? line,
    Color? accent,
    Color? accentHover,
    Color? soft,
    Color? water,
    Color? dots,
    Color? error,
    Color? errorSoft,
    Color? ocean,
    Color? forestStroke,
    Color? forest,
    Color? forestText,
    Color? forestSurface,
    Color? onForest,
    Color? forestMuted,
    Color? forestEdge,
    Color? forestSoft,
    Color? timelineConnector,
    List<Mvp3TonePair>? tones,
    List<BoxShadow>? cardShadow,
    List<BoxShadow>? dockShadow,
  }) =>
      Mvp3Tokens(
        brightness: brightness ?? this.brightness,
        ink: ink ?? this.ink,
        muted: muted ?? this.muted,
        ground: ground ?? this.ground,
        paper: paper ?? this.paper,
        line: line ?? this.line,
        accent: accent ?? this.accent,
        accentHover: accentHover ?? this.accentHover,
        soft: soft ?? this.soft,
        water: water ?? this.water,
        dots: dots ?? this.dots,
        error: error ?? this.error,
        errorSoft: errorSoft ?? this.errorSoft,
        ocean: ocean ?? this.ocean,
        forestStroke: forestStroke ?? this.forestStroke,
        forest: forest ?? this.forest,
        forestText: forestText ?? this.forestText,
        forestSurface: forestSurface ?? this.forestSurface,
        onForest: onForest ?? this.onForest,
        forestMuted: forestMuted ?? this.forestMuted,
        forestEdge: forestEdge ?? this.forestEdge,
        forestSoft: forestSoft ?? this.forestSoft,
        timelineConnector: timelineConnector ?? this.timelineConnector,
        tones: tones ?? this.tones,
        cardShadow: cardShadow ?? this.cardShadow,
        dockShadow: dockShadow ?? this.dockShadow,
      );

  @override
  Mvp3Tokens lerp(ThemeExtension<Mvp3Tokens>? other, double t) {
    if (other is! Mvp3Tokens) return this;
    return Mvp3Tokens(
      brightness: t < 0.5 ? brightness : other.brightness,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      ground: Color.lerp(ground, other.ground, t)!,
      paper: Color.lerp(paper, other.paper, t)!,
      line: Color.lerp(line, other.line, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentHover: Color.lerp(accentHover, other.accentHover, t)!,
      soft: Color.lerp(soft, other.soft, t)!,
      water: Color.lerp(water, other.water, t)!,
      dots: Color.lerp(dots, other.dots, t)!,
      error: Color.lerp(error, other.error, t)!,
      errorSoft: Color.lerp(errorSoft, other.errorSoft, t)!,
      ocean: Color.lerp(ocean, other.ocean, t)!,
      forestStroke: Color.lerp(forestStroke, other.forestStroke, t)!,
      forest: Color.lerp(forest, other.forest, t)!,
      forestText: Color.lerp(forestText, other.forestText, t)!,
      forestSurface: Color.lerp(forestSurface, other.forestSurface, t)!,
      onForest: Color.lerp(onForest, other.onForest, t)!,
      forestMuted: Color.lerp(forestMuted, other.forestMuted, t)!,
      forestEdge: Color.lerp(forestEdge, other.forestEdge, t)!,
      forestSoft: Color.lerp(forestSoft, other.forestSoft, t)!,
      timelineConnector: Color.lerp(timelineConnector, other.timelineConnector, t)!,
      tones: t < 0.5 ? tones : other.tones,
      cardShadow: t < 0.5 ? cardShadow : other.cardShadow,
      dockShadow: t < 0.5 ? dockShadow : other.dockShadow,
    );
  }
}

extension Mvp3ThemeContext on BuildContext {
  Mvp3Tokens get mvp3 =>
      Theme.of(this).extension<Mvp3Tokens>() ?? Mvp3Tokens.light;
}
