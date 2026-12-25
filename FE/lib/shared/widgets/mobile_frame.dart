import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Optional phone-preview frame retained for isolated widget tests.
class MobileFrame extends StatelessWidget {
  const MobileFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return ColoredBox(
      color: t.ground,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final desktop = constraints.maxWidth > 600;
          final width = desktop ? 390.0 : constraints.maxWidth;
          final height = desktop && constraints.maxHeight > 876
              ? 844.0
              : constraints.maxHeight;
          final frame = SizedBox(
            key: const Key('desktop-phone-frame'),
            width: width,
            height: height,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(desktop ? 36 : 0),
              child: MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(size: Size(width, height)),
                child: child,
              ),
            ),
          );
          if (!desktop) return Center(child: frame);
          return Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(36),
                border: Border.all(color: t.line, width: 1.5),
                boxShadow: t.cardShadow,
              ),
              child: frame,
            ),
          );
        },
      ),
    );
  }
}
