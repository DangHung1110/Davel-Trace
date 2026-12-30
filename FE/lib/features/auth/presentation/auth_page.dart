import 'package:flutter/material.dart';

import '../../../shared/widgets/app_alerts.dart';

const authArt = 'assets/images/travel-kit.png';
const authSea = Color(0xff006954);
const authSeaDark = Color(0xff074b42);

Color authBackground(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? authSeaDark : authSea;

/// Smooth bottom-to-top route transition for auth flows (Register, Recovery, Google consent).
Route<T> authSlideUpRoute<T>(WidgetBuilder builder) => PageRouteBuilder<T>(
  transitionDuration: const Duration(milliseconds: 360),
  reverseTransitionDuration: const Duration(milliseconds: 280),
  pageBuilder: (context, animation, secondaryAnimation) => builder(context),
  transitionsBuilder: (context, animation, secondaryAnimation, child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).animate(curved),
      child: FadeTransition(
        opacity: Tween<double>(begin: 0.72, end: 1).animate(curved),
        child: child,
      ),
    );
  },
);

class AuthAlertBanner extends StatelessWidget {
  const AuthAlertBanner({
    super.key,
    required this.message,
    this.isError = true,
    this.onDismiss,
  });

  final String message;
  final bool isError;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) => AppInlineAlert(
    message: message,
    kind: isError ? AppAlertKind.error : AppAlertKind.info,
    onDismiss: onDismiss,
    autoDismissAfter: onDismiss == null
        ? null
        : Duration(milliseconds: isError ? 5000 : 4000),
  );
}
Widget authWordmark(double size) => FittedBox(
  fit: BoxFit.scaleDown,
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Transform.rotate(
        angle: .65,
        child: Icon(
          Icons.navigation_rounded,
          color: const Color(0xffadf3d5),
          size: size,
        ),
      ),
      SizedBox(width: size * .18),
      Text(
        'Davel Trace',
        style: TextStyle(
          fontSize: size,
          color: Colors.white,
          fontWeight: FontWeight.w700,
          letterSpacing: -size * .04,
          height: 1.25,
        ),
      ),
    ],
  ),
);

class AuthPage extends StatelessWidget {
  const AuthPage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
    this.back,
    this.busy = false,
  });
  final String title, subtitle;
  final List<Widget> children;
  final VoidCallback? back;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final dark = base.brightness == Brightness.dark;
    final paper = dark ? const Color(0xff192a33) : Colors.white;
    final accent = dark ? const Color(0xff8ee6c6) : authSea;
    final ink = dark ? const Color(0xffeff7f9) : const Color(0xff102c3a);
    final muted = dark ? const Color(0xffb0c2ca) : const Color(0xff516772);
    return Scaffold(
      backgroundColor: dark ? authSeaDark : authSea,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 20, 12),
                    child: Row(
                      children: [
                        if (back != null)
                          IconButton(
                            onPressed: busy ? null : back,
                            tooltip: 'Quay lại',
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                            ),
                          )
                        else
                          const SizedBox(width: 12),
                        Flexible(child: authWordmark(22)),
                        const SizedBox(width: 12),
                        Image.asset(
                          authArt,
                          width: 84,
                          height: 98,
                          excludeFromSemantics: true,
                        ),
                      ],
                    ),
                  ),
                ),
                SliverLayoutBuilder(
                  builder: (context, constraints) => SliverToBoxAdapter(
                    child: Material(
                      color: paper,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(32),
                      ),
                      child: Container(
                        constraints: BoxConstraints(
                          minHeight:
                              (constraints.viewportMainAxisExtent -
                                      constraints.precedingScrollExtent)
                                  .clamp(0.0, double.infinity),
                        ),
                        padding: const EdgeInsets.fromLTRB(24, 30, 24, 18),
                        child: SafeArea(
                          top: false,
                          child: Theme(
                            data: base.copyWith(
                              colorScheme: base.colorScheme.copyWith(
                                primary: accent,
                                onPrimary: paper,
                                onSurface: ink,
                              ),
                              textButtonTheme: TextButtonThemeData(
                                style: TextButton.styleFrom(
                                  foregroundColor: accent,
                                  minimumSize: const Size(0, 48),
                                ),
                              ),
                              filledButtonTheme: FilledButtonThemeData(
                                style: FilledButton.styleFrom(
                                  backgroundColor: accent,
                                  foregroundColor: paper,
                                  minimumSize: const Size(0, 56),
                                  shape: const StadiumBorder(),
                                ),
                              ),
                              outlinedButtonTheme: OutlinedButtonThemeData(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 52),
                                  foregroundColor: accent,
                                  shape: const StadiumBorder(),
                                ),
                              ),
                              inputDecorationTheme: base.inputDecorationTheme
                                  .copyWith(
                                    filled: true,
                                    fillColor: dark
                                        ? const Color(0xff101c23)
                                        : const Color(0xfff1f5f6),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      borderSide: BorderSide(
                                        color: accent,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  title,
                                  style: TextStyle(
                                    fontSize: 28,
                                    color: ink,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -.9,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  subtitle,
                                  style: TextStyle(
                                    color: muted,
                                    fontSize: 14,
                                    height: 1.5,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                ...children,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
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
