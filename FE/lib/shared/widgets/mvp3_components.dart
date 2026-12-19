import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Davel Trace brand mark matching FE_preview/board-mvp3.html SVG.
class Mvp3BrandMark extends StatelessWidget {
  const Mvp3BrandMark({super.key, this.size = 36});
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _BrandMarkPainter(
          background: t.isDark ? Mvp3Primitives.accentLight : t.accent,
          highlight: const Color(0xFF95DCC6),
        ),
      ),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter({
    required this.background,
    required this.highlight,
  });

  final Color background;
  final Color highlight;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 40;
    final sy = size.height / 40;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(13 * sx),
    );
    canvas.drawRRect(rrect, Paint()..color = background);

    final sail = Path()
      ..moveTo(8 * sx, 29 * sy)
      ..lineTo(17 * sx, 10 * sy)
      ..quadraticBezierTo(19 * sx, 6 * sy, 22 * sx, 10 * sy)
      ..lineTo(32 * sx, 29 * sy)
      ..lineTo(20 * sx, 23 * sy)
      ..close();
    canvas.drawPath(sail, Paint()..color = Colors.white);

    final shadow = Path()
      ..moveTo(20 * sx, 23 * sy)
      ..lineTo(22 * sx, 10 * sy)
      ..lineTo(32 * sx, 29 * sy)
      ..close();
    canvas.drawPath(shadow, Paint()..color = highlight);
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter oldDelegate) =>
      oldDelegate.background != background ||
      oldDelegate.highlight != highlight;
}

/// Top page title bar matching `.page-title` in FE_preview/mvp3/ui.css.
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
    this.onTap,
    this.onFacesTap,
  });

  final String title;
  final String subtitle;
  final double height;
  final List<String> memberInitials;
  final VoidCallback? onTap;
  final VoidCallback? onFacesTap;

  @override
  Widget build(BuildContext context) {
    final m2 = context.mvp2Map;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 22;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Mvp3Radii.trip),
        border: Border.all(color: m2.borderTactile, width: 1.5),
        boxShadow: m2.tactileShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Mvp3Radii.trip - 1.5),
        child: Material(
          color: Mvp3Primitives.coverFallback,
          child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: largeText ? 0 : height),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/da-nang-bridge.jpg',
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
                const Positioned.fill(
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
                      if (memberInitials.isNotEmpty)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Mvp3AvatarStack(
                            initials: memberInitials,
                            onTap: onFacesTap,
                          ),
                        )
                      else
                        SizedBox(height: largeText ? 12 : (height * 0.36).clamp(32, 72)),
                      if (memberInitials.isNotEmpty)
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
                  style: Mvp2MapTokens.mono(
                    TextStyle(
                      color: t.ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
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
                        color: active ? context.mvp2Map.primary : t.soft,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: context.mvp2Map.borderTactile,
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '$index',
                        style: Mvp2MapTokens.mono(
                          TextStyle(
                            color: active
                                ? context.mvp2Map.primaryInk
                                : t.ink,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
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
  });

  final String caption;
  final String spentText;
  final String remainingText;
  final double ratio;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final m2 = context.mvp2Map;
    final clamped = ratio.clamp(0.0, 1.0);
    final pct = (ratio * 100).round();
    final overBudget = ratio > 1.0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: overBudget ? t.errorSoft : t.soft,
        borderRadius: BorderRadius.circular(Mvp3Radii.budget),
        border: Border.all(
          color: overBudget ? t.error : m2.borderTactile,
          width: 1.5,
        ),
        boxShadow: m2.tactileShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            caption,
            style: TextStyle(
              color: overBudget ? t.error : t.accent,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          RichText(
            text: TextSpan(
              style: Mvp2MapTokens.mono(
                TextStyle(
                  color: overBudget ? t.error : t.ink,
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.0,
                ),
              ),
              children: [
                TextSpan(text: spentText),
                if (unit.isNotEmpty)
                  TextSpan(
                    text: ' $unit',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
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
            decoration: BoxDecoration(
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
