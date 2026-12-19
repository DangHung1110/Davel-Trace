import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Constrains the Navigator, so dialogs, editors and account pages share the shell.
class MobileFrame extends StatelessWidget {
  const MobileFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.surfaceHigh,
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
            borderRadius: BorderRadius.circular(desktop ? 30 : 0),
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(size: Size(width, height)),
              child: child,
            ),
          ),
        );
        if (!desktop) return Center(child: frame);
        return Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: const Color(0xFFD5DFEA), width: 1.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1F0F172A),
                  blurRadius: 36,
                  offset: Offset(0, 18),
                ),
                BoxShadow(
                  color: Color(0x0D0F172A),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: frame,
          ),
        );
      },
    ),
  );
}
