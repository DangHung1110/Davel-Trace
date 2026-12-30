import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Davel Trace brand mark — vibrant emerald-lagoon pin with golden route trace.
class Mvp3BrandMark extends StatelessWidget {
  const Mvp3BrandMark({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.30),
        boxShadow: [
          BoxShadow(
            color: (t.isDark ? const Color(0xFF14B8A6) : const Color(0xFF065F46))
                .withValues(alpha: t.isDark ? 0.28 : 0.24),
            blurRadius: size * 0.24,
            offset: Offset(0, size * 0.08),
          ),
        ],
      ),
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _BrandMarkPainter(
            dark: t.isDark,
          ),
        ),
      ),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final sx = w / 48;
    final sy = h / 48;

    // 1. Rich emerald-to-lagoon squircle badge with subtle top sheen.
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(14.5 * sx),
    );
    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark
            ? const [Color(0xFF0F766E), Color(0xFF14B8A6), Color(0xFF2DD4BF)]
            : const [Color(0xFF055945), Color(0xFF0B8063), Color(0xFF14B8A6)],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(rrect, bgPaint);

    // Subtle specular arc along top edge for depth.
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawCircle(
      Offset(12 * sx, 4 * sy),
      20 * sx,
      Paint()..color = Colors.white.withValues(alpha: 0.14),
    );
    // Subtle ocean wave curve at bottom.
    final wave = Path()
      ..moveTo(-2 * sx, 40 * sy)
      ..quadraticBezierTo(15 * sx, 34 * sy, 28 * sx, 39 * sy)
      ..quadraticBezierTo(38 * sx, 43 * sy, 50 * sx, 37 * sy)
      ..lineTo(50 * sx, 50 * sy)
      ..lineTo(-2 * sx, 50 * sy)
      ..close();
    canvas.drawPath(wave, Paint()..color = Colors.black.withValues(alpha: 0.12));
    canvas.restore();

    // 2. Bold sculpted white travel map-pin silhouette.
    final pin = Path()
      ..moveTo(24 * sx, 40.5 * sy)
      ..cubicTo(17.5 * sx, 33.4 * sy, 11.5 * sx, 26.8 * sy, 11.5 * sx, 20.4 * sy)
      ..cubicTo(11.5 * sx, 13.0 * sy, 17.1 * sx, 7.5 * sy, 24.0 * sx, 7.5 * sy)
      ..cubicTo(30.9 * sx, 7.5 * sy, 36.5 * sx, 13.0 * sy, 36.5 * sx, 20.4 * sy)
      ..cubicTo(36.5 * sx, 26.8 * sy, 30.5 * sx, 33.4 * sy, 24.0 * sx, 40.5 * sy)
      ..close();
    canvas.drawPath(pin, Paint()..color = Colors.white);

    // 3. Inner emerald circular cutout with glowing golden route trace ("Trace").
    canvas.drawCircle(
      Offset(24 * sx, 20.2 * sy),
      8.0 * sx,
      Paint()
        ..color = dark ? const Color(0xFF0B6A62) : const Color(0xFF076B53),
    );

    // Winding route curve inside the pin.
    final trace = Path()
      ..moveTo(19.6 * sx, 24.4 * sy)
      ..cubicTo(19.8 * sx, 20.6 * sy, 27.6 * sx, 22.0 * sy, 27.8 * sx, 16.4 * sy);
    canvas.drawPath(
      trace,
      Paint()
        ..color = const Color(0xFFFCD34D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6 * sx
        ..strokeCap = StrokeCap.round,
    );

    // Origin & destination dots on the route trace.
    canvas.drawCircle(
      Offset(19.6 * sx, 24.4 * sy),
      1.9 * sx,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(27.8 * sx, 16.2 * sy),
      2.3 * sx,
      Paint()..color = const Color(0xFFFBBF24),
    );

    // Crisp golden compass sparkle at top-right corner of the badge.
    final star = Path()
      ..moveTo(39.0 * sx, 7.5 * sy)
      ..quadraticBezierTo(39.0 * sx, 10.6 * sy, 42.0 * sx, 10.6 * sy)
      ..quadraticBezierTo(39.0 * sx, 10.6 * sy, 39.0 * sx, 13.7 * sy)
      ..quadraticBezierTo(39.0 * sx, 10.6 * sy, 36.0 * sx, 10.6 * sy)
      ..quadraticBezierTo(39.0 * sx, 10.6 * sy, 39.0 * sx, 7.5 * sy)
      ..close();
    canvas.drawPath(star, Paint()..color = const Color(0xFFFDE68A));
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter oldDelegate) =>
      oldDelegate.dark != dark;
}

/// Top page title bar.
class Mvp3PageTitle extends StatelessWidget {
  const Mvp3PageTitle({
    super.key,
    required this.title,
    this.primary = true,
    this.onBack,
    this.backKey,
    this.trailing,
  });

  final String title;
  final bool primary;
  final VoidCallback? onBack;
  final Key? backKey;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Container(
      constraints: BoxConstraints(
        minHeight: primary
            ? Mvp3Spacing.pageTitlePrimaryHeight
            : Mvp3Spacing.pageTitleSubHeight,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Mvp3Spacing.phoneHorizontal,
        vertical: 6,
      ),
      color: t.paper,
      child: Row(
        children: [
          if (onBack != null) ...[
            IconButton(
              key: backKey,
              onPressed: onBack,
              tooltip: 'Quay lại',
              icon: Icon(Icons.chevron_left_rounded, color: t.ink, size: 26),
              style: IconButton.styleFrom(
                minimumSize: const Size(40, 40),
                padding: EdgeInsets.zero,
              ),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: t.ink,
                fontSize: primary ? 27 : 23,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.75,
                height: 1.2,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Circular subtle action icon button (`.page-title > svg:last-child`).
class Mvp3CircleIconButton extends StatelessWidget {
  const Mvp3CircleIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background ?? t.ground,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(icon, size: 19, color: foreground ?? t.ink),
          ),
        ),
      ),
    );
  }
}

/// Section heading (`<h3>Title<small>Right</small></h3>`).
class Mvp3SectionHeading extends StatelessWidget {
  const Mvp3SectionHeading({
    super.key,
    required this.title,
    this.trailingText,
    this.trailing,
    this.topSpacing = 18,
    this.bottomSpacing = 10,
  });

  final String title;
  final String? trailingText;
  final Widget? trailing;
  final double topSpacing;
  final double bottomSpacing;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Padding(
      padding: EdgeInsets.only(top: topSpacing, bottom: bottomSpacing),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: t.ink,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.55,
              ),
            ),
          ),
          if (trailing != null)
            trailing!
          else if (trailingText != null && trailingText!.isNotEmpty)
            Text(
              trailingText!,
              style: TextStyle(
                color: t.accent,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
        ],
      ),
    );
  }
}

/// Component 01: Primary & Outline pill buttons with Default/Loading/Error states.
class Mvp3ActionButton extends StatelessWidget {
  const Mvp3ActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.error = false,
    this.outline = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool error;
  final bool outline;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (loading) ...[
          SizedBox(
            width: 17,
            height: 17,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: outline ? t.accent : t.onAccent,
            ),
          ),
          const SizedBox(width: 10),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (!loading && icon != null) ...[
          const SizedBox(width: 8),
          Icon(icon, size: 18),
        ],
      ],
    );

    if (outline) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: loading ? null : onPressed,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, Mvp3Spacing.actionMinHeight),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Mvp3Radii.pill),
            ),
            side: BorderSide(color: error ? t.error : t.line),
            foregroundColor: error ? t.error : t.ink,
          ),
          child: content,
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, Mvp3Spacing.actionMinHeight),
          backgroundColor: error ? t.error : t.accent,
          foregroundColor: t.onAccent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Mvp3Radii.pill),
          ),
        ),
        child: content,
      ),
    );
  }
}

/// Component 02: Search bar + Choice chips matching `.search` and `.chips`.
class Mvp3SearchField extends StatelessWidget {
  const Mvp3SearchField({
    super.key,
    required this.hint,
    this.controller,
    this.onChanged,
    this.onTap,
    this.onFilterTap,
    this.readOnly = false,
    this.elevated = false,
  });

  final String hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final VoidCallback? onFilterTap;
  final bool readOnly;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: elevated ? t.paper : t.ground,
        borderRadius: BorderRadius.circular(Mvp3Radii.search),
        border: elevated ? Border.all(color: t.forestStroke, width: 1.5) : null,
        boxShadow: elevated ? t.forestTactileShadow : null,
      ),
      child: SizedBox(
        height: Mvp3Spacing.searchHeight,
        child: Row(
          children: [
            const SizedBox(width: 16),
            Icon(Icons.search_rounded, size: 19, color: t.muted),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: controller,
                readOnly: readOnly,
                onTap: onTap,
                onChanged: onChanged,
                style: TextStyle(color: t.ink, fontSize: 15, fontWeight: FontWeight.w500),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: TextStyle(color: t.muted, fontSize: 15),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
            if (onFilterTap != null) ...[
              Container(width: 1, height: 22, color: t.line),
              IconButton(
                onPressed: onFilterTap,
                tooltip: 'Bộ lọc',
                icon: Icon(Icons.tune_rounded, size: 19, color: t.ink),
              ),
            ] else
              const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }
}

class Mvp3ChoiceChipRow extends StatelessWidget {
  const Mvp3ChoiceChipRow({
    super.key,
    required this.items,
    required this.selectedIndices,
    required this.onSelected,
  });

  final List<String> items;
  final Set<int> selectedIndices;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var i = 0; i < items.length; i++)
          Material(
            color: selectedIndices.contains(i) ? t.soft : t.ground,
            borderRadius: BorderRadius.circular(Mvp3Radii.lg),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onSelected(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                child: Text(
                  items[i],
                  style: TextStyle(
                    color: selectedIndices.contains(i) ? t.accent : t.muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Component 03: Trip cover card (`.trip`) with image, dark-teal scrim, faces.
class Mvp3TripCoverCard extends StatelessWidget {
  const Mvp3TripCoverCard({
    super.key,
    required this.title,
    required this.subtitle,
    this.height = Mvp3Spacing.tripCoverHeight,
    this.memberInitials = const [],
    this.cover,
    this.shadeCover = true,
    this.onTap,
    this.onFacesTap,
    this.topAction,
  });

  final String title;
  final String subtitle;
  final double height;
  final List<String> memberInitials;
  final Widget? cover;
  final bool shadeCover;
  final VoidCallback? onTap;
  final VoidCallback? onFacesTap;
  final Widget? topAction;

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 22;
    return ClipRRect(
      borderRadius: BorderRadius.circular(Mvp3Radii.trip),
      child: Material(
        color: Mvp3Primitives.coverFallback,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: double.infinity,
              minHeight: largeText ? 0 : height,
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: cover ?? Image.asset(
                    'assets/images/da-nang-bridge.jpg',
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
                if (shadeCover) const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.0, 0.35, 1.0],
                        colors: [
                          Colors.transparent,
                          Mvp3Primitives.coverScrimMid,
                          Mvp3Primitives.coverScrimBottom,
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 15, 18, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (topAction != null)
                        Align(alignment: Alignment.centerRight, child: topAction)
                      else if (memberInitials.isNotEmpty)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Mvp3AvatarStack(
                            initials: memberInitials,
                            onTap: onFacesTap,
                          ),
                        )
                      else
                        SizedBox(height: largeText ? 12 : (height * 0.36).clamp(32, 72)),
                      if (memberInitials.isNotEmpty || topAction != null)
                        SizedBox(height: largeText ? 12 : (height * 0.2).clamp(20, 48)),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1.0,
                          height: 1.12,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Editorial auto-sliding Da Nang landmark showcase banner.
/// Tapping opens the interactive 3D map.
class Mvp3DaNangShowcaseBanner extends StatefulWidget {
  const Mvp3DaNangShowcaseBanner({
    super.key,
    required this.onTap,
    this.height = 228,
  });

  final VoidCallback? onTap;
  final double height;

  @override
  State<Mvp3DaNangShowcaseBanner> createState() =>
      _Mvp3DaNangShowcaseBannerState();
}

class _Mvp3DaNangShowcaseBannerState extends State<Mvp3DaNangShowcaseBanner> {
  static const _slides = [
    (
      asset: 'assets/images/danang-bana-hills.jpg',
      title: 'Sun World Bà Nà Hills',
      tagline: 'Cầu Vàng giữa biển mây và khí hậu mát dịu quanh năm.',
      climate: 'Hòa Vang · 18–24°C',
    ),
    (
      asset: 'assets/images/danang-my-khe.jpg',
      title: 'Biển Mỹ Khê',
      tagline: 'Bờ cát trắng mịn đón nắng sớm và làn nước xanh trong.',
      climate: 'Sơn Trà · 26–30°C',
    ),
    (
      asset: 'assets/images/danang-son-tra.jpg',
      title: 'Bán đảo Sơn Trà',
      tagline: 'Cung đường ven biển ôm trọn vịnh xanh và Chùa Linh Ứng.',
      climate: 'Sơn Trà · 24–28°C',
    ),
    (
      asset: 'assets/images/danang-dragon-bridge.jpg',
      title: 'Cầu Rồng & Sông Hàn',
      tagline: 'Nhịp sống rực rỡ hai bờ sông Hàn mỗi buổi hoàng hôn.',
      climate: 'Hải Châu · 25–29°C',
    ),
    (
      asset: 'assets/images/danang-marble-mountains.jpg',
      title: 'Ngũ Hành Sơn',
      tagline: 'Năm ngọn núi đá vôi cổ kính ẩn mình bên bờ biển.',
      climate: 'Ngũ Hành Sơn · 26–30°C',
    ),
  ];

  late final PageController _controller = PageController();
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_controller.hasClients) return;
      if (MediaQuery.disableAnimationsOf(context)) return;
      final next = (_index + 1) % _slides.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 22;
    final bannerHeight = largeText ? widget.height + 36 : widget.height;
    return ClipRRect(
      borderRadius: BorderRadius.circular(Mvp3Radii.trip),
      child: SizedBox(
        width: double.infinity,
        height: bannerHeight,
        child: Stack(
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: _slides.length,
              onPageChanged: (value) => setState(() => _index = value),
              itemBuilder: (context, i) {
                final slide = _slides[i];
                return Material(
                  color: Mvp3Primitives.coverFallback,
                  child: InkWell(
                    onTap: widget.onTap,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          slide.asset,
                          fit: BoxFit.cover,
                          alignment: Alignment.center,
                          excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => Image.asset(
                            'assets/images/da-nang-bridge.jpg',
                            fit: BoxFit.cover,
                            excludeFromSemantics: true,
                          ),
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: [0.0, 0.48, 1.0],
                              colors: [
                                Color(0x33081E2B),
                                Color(0x00081E2B),
                                Color(0xD9081E2B),
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0x73081E2B),
                                        borderRadius: BorderRadius.circular(
                                          Mvp3Radii.full,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.wb_sunny_outlined,
                                            size: 13,
                                            color: Colors.white,
                                          ),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              slide.climate,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.92,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        Mvp3Radii.full,
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.map_outlined,
                                          size: 13,
                                          color: Mvp3Primitives.inkLight,
                                        ),
                                        SizedBox(width: 4),
                                        Text(
                                          'Bản đồ 3D',
                                          style: TextStyle(
                                            color: Mvp3Primitives.inkLight,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(right: 4),
                                    child: Text(
                                      slide.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.4,
                                        height: 1.15,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Padding(
                                    padding: const EdgeInsets.only(right: 72),
                                    child: Text(
                                      slide.tagline,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.92,
                                        ),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        height: 1.32,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            Positioned(
              right: 16,
              bottom: 18,
              child: IgnorePointer(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < _slides.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 240),
                        margin: const EdgeInsets.only(left: 5),
                        width: i == _index ? 18 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: i == _index
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Overlapping circular member badges (`.faces`).
class Mvp3AvatarStack extends StatelessWidget {
  const Mvp3AvatarStack({
    super.key,
    required this.initials,
    this.onTap,
  });

  final List<String> initials;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final visible = initials.take(4).toList();
    final width = 33.0 + (visible.length - 1).clamp(0, 4) * 26.0;
    final stack = SizedBox(
      width: width,
      height: 33,
      child: Stack(
        children: [
          for (var i = 0; i < visible.length; i++)
            Positioned(
              left: i * 26.0,
              child: Container(
                width: 33,
                height: 33,
                decoration: BoxDecoration(
                  color: t.toneAt(i).background,
                  shape: BoxShape.circle,
                  border: Border.all(color: t.paper, width: 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  visible[i],
                  style: TextStyle(
                    color: t.toneAt(i).foreground,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (onTap == null) return stack;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: stack,
    );
  }
}

/// Component 04: Timeline stop row (`.stop`) with time, numbered circle, dashed stem.
class Mvp3StopRow extends StatelessWidget {
  const Mvp3StopRow({
    super.key,
    required this.index,
    required this.timeText,
    required this.title,
    required this.subtitle,
    this.active = false,
    this.showConnector = true,
    this.onTap,
    this.trailing,
  });

  final int index;
  final String timeText;
  final String title;
  final String subtitle;
  final bool active;
  final bool showConnector;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Mvp3Radii.sm),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Mvp3Spacing.stopMinHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 48,
                child: Text(
                  timeText,
                  style: TextStyle(
                    color: t.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 26,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: active ? t.accent : t.soft,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '$index',
                        style: TextStyle(
                          color: active ? t.onAccent : t.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ),
                    if (showConnector)
                      CustomPaint(
                        size: const Size(2, 24),
                        painter: _DashedLinePainter(color: t.timelineConnector),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: t.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: t.muted,
                          fontSize: 13,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null)
                trailing!
              else
                Icon(Icons.more_vert_rounded, size: 18, color: t.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    double y = 3;
    while (y < size.height) {
      canvas.drawLine(
        Offset(size.width / 2, y),
        Offset(size.width / 2, (y + 3).clamp(0, size.height)),
        paint,
      );
      y += 6;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Component 06: Budget hero summary card (`.budget`) + category breakdown.
class Mvp3BudgetCard extends StatelessWidget {
  const Mvp3BudgetCard({
    super.key,
    required this.caption,
    required this.spentText,
    required this.remainingText,
    required this.ratio,
    this.unit = 'đ',
    this.footnote,
  });

  final String caption;
  final String spentText;
  final String remainingText;
  final double ratio;
  final String unit;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final clamped = ratio.clamp(0.0, 1.0);
    final pct = (ratio * 100).round();
    final overBudget = ratio > 1.0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: overBudget ? t.errorSoft : t.soft,
        borderRadius: BorderRadius.circular(Mvp3Radii.budget),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            caption,
            style: TextStyle(
              color: overBudget ? t.error : t.accent,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          RichText(
            text: TextSpan(
              style: TextStyle(
                fontFamily: 'Be Vietnam Pro',
                color: overBudget ? t.error : t.accent,
                fontSize: 34,
                fontWeight: FontWeight.w700,
                letterSpacing: -1.0,
                fontFeatures: AppTheme.tabularFigures,
              ),
              children: [
                TextSpan(text: spentText),
                if (unit.isNotEmpty)
                  TextSpan(
                    text: ' $unit',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: clamped,
              minHeight: 7,
              backgroundColor: (overBudget ? t.error : t.accent)
                  .withValues(alpha: 0.22),
              color: overBudget ? t.error : t.accent,
            ),
          ),
          const SizedBox(height: 9),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  remainingText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: overBudget ? t.error : t.accent,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$pct%',
                style: TextStyle(
                  color: overBudget ? t.error : t.accent,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ],
          ),
          if (footnote != null && footnote!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              footnote!,
              style: TextStyle(
                color: (overBudget ? t.error : t.accent).withValues(alpha: 0.82),
                fontSize: 12,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Standard list row matching `.row` in board.css + mvp3/ui.css.
class Mvp3ListRow extends StatelessWidget {
  const Mvp3ListRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.trailing,
    this.toneIndex = 0,
    this.showDivider = true,
    this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? trailingText;
  final Widget? trailing;
  final int toneIndex;
  final bool showDivider;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final tone = danger
        ? Mvp3TonePair(background: t.errorSoft, foreground: t.error)
        : t.toneAt(toneIndex);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Mvp3Radii.sm),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Mvp3Spacing.rowMinHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: tone.background,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, size: 19, color: tone.foreground),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: danger ? t.error : t.ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: t.muted,
                              fontSize: 13,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 8),
                    trailing!,
                  ] else if (trailingText != null && trailingText!.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(
                      trailingText!,
                      style: TextStyle(
                        color: t.ink,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ] else if (onTap != null) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right_rounded, size: 20, color: t.muted),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (showDivider) Divider(height: 1, color: t.line),
      ],
    );
  }
}

/// Component 07: Group Vote option bar (`.vote .option`).
class Mvp3VoteOptionTile extends StatelessWidget {
  const Mvp3VoteOptionTile({
    super.key,
    required this.label,
    required this.votes,
    required this.fraction,
    required this.selected,
    this.onTap,
  });

  final String label;
  final int votes;
  final double fraction;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: t.ground,
        borderRadius: BorderRadius.circular(Mvp3Radii.sm),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(
              minHeight: Mvp3Spacing.voteOptionMinHeight,
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Mvp3Radii.sm),
              border: selected
                  ? Border.all(color: t.accent, width: 1.5)
                  : null,
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: fraction.clamp(0.0, 1.0),
                    child: ColoredBox(color: t.soft),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            color: t.ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (selected) ...[
                        Icon(Icons.check_rounded, size: 16, color: t.accent),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        '$votes',
                        style: TextStyle(
                          color: t.ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Empty / Loading / Error state notice matching `.sample .message`.
class Mvp3StateNotice extends StatelessWidget {
  const Mvp3StateNotice({
    super.key,
    required this.icon,
    required this.message,
    this.detail,
    this.isError = false,
    this.isLoading = false,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? detail;
  final bool isError;
  final bool isLoading;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final fg = isError ? t.error : t.muted;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      decoration: BoxDecoration(
        color: isError ? t.errorSoft : t.ground,
        borderRadius: BorderRadius.circular(Mvp3Radii.lg),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLoading)
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.2, color: t.accent),
            )
          else
            Icon(icon, size: 28, color: fg),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: fg,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (detail != null && detail!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              detail!,
              textAlign: TextAlign.center,
              style: TextStyle(color: t.muted, fontSize: 13),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 12),
            TextButton(
              onPressed: onAction,
              child: Text(
                actionLabel!,
                style: TextStyle(
                  color: t.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
