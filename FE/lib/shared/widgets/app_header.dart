import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'mvp3_components.dart';

class AppHeader extends StatelessWidget {
  const AppHeader({
    super.key,
    this.trailing,
    this.compact = false,
    this.section = 'Lịch trình',
    this.showThemeToggle = false,
  });

  final Widget? trailing;
  final bool compact;
  final String section;
  final bool showThemeToggle;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final themeCtrl = ThemeControllerScope.maybeOf(context);
    final isBrand = section == 'Davel Trace';
    return Container(
      constraints: BoxConstraints(
        minHeight: compact
            ? Mvp3Spacing.pageTitleSubHeight
            : Mvp3Spacing.pageTitlePrimaryHeight,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Mvp3Spacing.phoneHorizontal,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: t.paper,
        border: Border(bottom: BorderSide(color: t.line)),
      ),
      child: Row(
        children: [
          if (isBrand) ...[
            const Mvp3BrandMark(size: 32),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              section,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: t.ink,
                fontWeight: FontWeight.w700,
                fontSize: isBrand ? 21 : (compact ? 23 : 27),
                letterSpacing: isBrand ? -0.8 : -0.75,
                height: 1.2,
              ),
            ),
          ),
          if (showThemeToggle && themeCtrl != null) ...[
            Mvp3CircleIconButton(
              key: const Key('theme-toggle-button'),
              icon: t.isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              tooltip: t.isDark ? 'Chuyển sang sáng (Cát sáng)' : 'Chuyển sang tối (Xanh vịnh)',
              onPressed: themeCtrl.toggle,
            ),
            if (trailing != null) const SizedBox(width: 8),
          ],
          ?trailing,
        ],
      ),
    );
  }
}
