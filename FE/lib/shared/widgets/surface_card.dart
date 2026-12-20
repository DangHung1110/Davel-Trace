import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.radius = Mvp3Radii.lg,
    this.borderColor,
    this.onTap,
    this.elevated = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double radius;
  final Color? borderColor;
  final VoidCallback? onTap;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final bg = color ?? t.paper;
    final isPaper = bg == t.paper || color == null;
    final resolvedBorder =
        borderColor ?? (isPaper && !elevated ? t.line : Colors.transparent);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: resolvedBorder == Colors.transparent
          ? BorderSide.none
          : BorderSide(
              color: resolvedBorder,
              width: borderColor != null && borderColor != t.line ? 1.5 : 1,
            ),
    );
    final inner = Padding(padding: padding, child: child);
    final material = Material(
      color: bg,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? inner
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(radius),
              child: inner,
            ),
    );
    if (!elevated) return material;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: t.cardShadow,
      ),
      child: material,
    );
  }
}

/// Solid architectural coastal-ink hero card (no gradient) matching MVP 3.
class HeroBannerCard extends StatelessWidget {
  const HeroBannerCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = Mvp3Radii.budget,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final surface = t.isDark
        ? Mvp3Primitives.paperDark
        : Mvp3Primitives.inkLight;
    final accentBar = t.isDark
        ? Mvp3Primitives.accentDark
        : Mvp3Primitives.forestLight;
    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: t.isDark
              ? t.line
              : Colors.white.withValues(alpha: 0.08),
        ),
        boxShadow: t.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 3, color: accentBar),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// Clean section heading with optional trailing metadata or action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.subtitle,
  });

  final String title;
  final Widget? trailing;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            ?trailing,
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle!, style: text.bodySmall),
        ],
      ],
    );
  }
}

/// Compact pill status or category badge (always paired with text/icon).
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    this.icon,
    this.background,
    this.foreground,
  });

  final String label;
  final IconData? icon;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final bg = background ?? t.soft;
    final fg = foreground ?? t.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Mvp3Radii.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13.5, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Circular icon badge matching `.tone` in FE_preview/mvp3/ui.css.
class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    required this.icon,
    this.background,
    this.foreground,
    this.size = 42,
    this.iconSize = 19,
    this.radius = 999,
  });

  final IconData icon;
  final Color? background;
  final Color? foreground;
  final double size;
  final double iconSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final bg = background ?? t.soft;
    final fg = foreground ?? t.accent;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: iconSize, color: fg),
    );
  }
}

/// Grouped container wrapping rows with MVP 3 hairline dividers.
class GroupedSettingsCard extends StatelessWidget {
  const GroupedSettingsCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final spaced = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      spaced.add(children[i]);
      if (i < children.length - 1) {
        spaced.add(Divider(height: 1, indent: 68, color: t.line));
      }
    }
    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(mainAxisSize: MainAxisSize.min, children: spaced),
    );
  }
}

/// Standard interactive row inside a [GroupedSettingsCard].
class GroupedActionRow extends StatelessWidget {
  const GroupedActionRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.iconBackground,
    this.iconColor,
    this.trailing,
    this.showChevron = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? iconBackground;
  final Color? iconColor;
  final Widget? trailing;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Mvp3Spacing.rowMinHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              IconBadge(
                icon: icon,
                background: iconBackground ?? t.soft,
                foreground: iconColor ?? t.accent,
                size: 42,
                iconSize: 19,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: text.titleSmall?.copyWith(
                        fontSize: 15.5,
                        color: t.ink,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: text.bodySmall?.copyWith(color: t.muted),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              if (showChevron) ...[
                const SizedBox(width: 6),
                Icon(Icons.chevron_right_rounded, size: 20, color: t.muted),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Crisp avatar circle showing user initials with MVP 3 tone palettes (.t0..t3).
class AvatarInitials extends StatelessWidget {
  const AvatarInitials({
    super.key,
    required this.label,
    this.size = 42,
    this.background,
    this.foreground,
  });

  final String label;
  final double size;
  final Color? background;
  final Color? foreground;

  String _initials(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '?';
    final clean = trimmed.contains('@') ? trimmed.split('@').first : trimmed;
    final parts = clean
        .split(RegExp(r'[\s._-]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final hash = label.codeUnits.fold<int>(0, (acc, c) => acc + c);
    final tone = t.toneAt(hash);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? tone.background,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        _initials(label),
        style: TextStyle(
          color: foreground ?? tone.foreground,
          fontSize: size * 0.36,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
    );
  }
}

/// Pinned thumb-zone bottom bar with clean top hairline and safe-area padding.
class StickyBottomBar extends StatelessWidget {
  const StickyBottomBar({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 10, 20, 14),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Container(
      decoration: BoxDecoration(
        color: t.paper,
        border: Border(top: BorderSide(color: t.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
