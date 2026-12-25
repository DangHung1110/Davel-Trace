import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

enum AppAlertKind { info, success, warning, error }

OverlayEntry? _activeAlertEntry;

void _removeActiveAlert() {
  final entry = _activeAlertEntry;
  _activeAlertEntry = null;
  entry?.remove();
}

void showAppAlert(
  BuildContext context,
  String message, {
  AppAlertKind kind = AppAlertKind.info,
  Duration duration = const Duration(seconds: 4),
}) {
  final trimmed = message.trim();
  if (trimmed.isEmpty) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final t = context.mvp3;
  final (bg, fg, icon) = switch (kind) {
    AppAlertKind.success => (
      t.isDark ? const Color(0xFF143C31) : const Color(0xFF0E6B53),
      Colors.white,
      Icons.check_circle_rounded,
    ),
    AppAlertKind.error => (
      t.isDark ? const Color(0xFF5A1D22) : const Color(0xFFC23039),
      Colors.white,
      Icons.error_outline_rounded,
    ),
    AppAlertKind.warning => (
      t.isDark ? const Color(0xFF4A3614) : const Color(0xFF8C5A08),
      Colors.white,
      Icons.warning_amber_rounded,
    ),
    AppAlertKind.info => (
      t.isDark ? const Color(0xFF1B3440) : const Color(0xFF16323F),
      Colors.white,
      Icons.info_outline_rounded,
    ),
  };
  _removeActiveAlert();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (overlayContext) => _TopAppAlertToast(
      message: trimmed,
      background: bg,
      foreground: fg,
      icon: icon,
      duration: duration,
      onDismissed: () {
        if (identical(_activeAlertEntry, entry)) {
          _activeAlertEntry = null;
        }
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _activeAlertEntry = entry;
  overlay.insert(entry);
}

class _TopAppAlertToast extends StatefulWidget {
  const _TopAppAlertToast({
    required this.message,
    required this.background,
    required this.foreground,
    required this.icon,
    required this.duration,
    required this.onDismissed,
  });

  final String message;
  final Color background;
  final Color foreground;
  final IconData icon;
  final Duration duration;
  final VoidCallback onDismissed;

  @override
  State<_TopAppAlertToast> createState() => _TopAppAlertToastState();
}

class _TopAppAlertToastState extends State<_TopAppAlertToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    reverseDuration: const Duration(milliseconds: 180),
  );
  Timer? _timer;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_controller.forward());
    _timer = Timer(widget.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (_dismissing || !mounted) return;
    _dismissing = true;
    _timer?.cancel();
    _timer = null;
    try {
      await _controller.reverse();
    } catch (_) {
      // Ignore if disposed mid-animation.
    }
    if (mounted) widget.onDismissed();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return Positioned(
      top: topInset + 10,
      left: 16,
      right: 16,
      child: IgnorePointer(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, -0.35),
                end: Offset.zero,
              ).animate(curve),
              child: FadeTransition(
                opacity: curve,
                child: Semantics(
                  liveRegion: true,
                  child: Material(
                    color: widget.background,
                    elevation: 6,
                    shadowColor: Colors.black38,
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                      child: Row(
                        children: [
                          Icon(widget.icon, color: widget.foreground, size: 19),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              widget.message,
                              style: TextStyle(
                                color: widget.foreground,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void showAppSuccess(BuildContext context, String message) =>
    showAppAlert(context, message, kind: AppAlertKind.success);

void showAppError(BuildContext context, String message) => showAppAlert(
  context,
  message,
  kind: AppAlertKind.error,
  duration: const Duration(seconds: 5),
);

void showAppInfo(BuildContext context, String message) =>
    showAppAlert(context, message, kind: AppAlertKind.info);

/// Compact, dark-mode-safe inline alert banner for forms and panels.
class AppInlineAlert extends StatelessWidget {
  const AppInlineAlert({
    super.key,
    required this.message,
    this.kind = AppAlertKind.error,
    this.onDismiss,
    this.actionLabel,
    this.actionKey,
    this.onAction,
  });

  final String message;
  final AppAlertKind kind;
  final VoidCallback? onDismiss;
  final String? actionLabel;
  final Key? actionKey;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final (bg, border, fg, icon) = switch (kind) {
      AppAlertKind.error => (
        t.errorSoft,
        t.error.withValues(alpha: 0.28),
        t.error,
        Icons.error_outline_rounded,
      ),
      AppAlertKind.warning => (
        t.isDark ? const Color(0xFF332917) : const Color(0xFFFFF5E0),
        const Color(0xFFD99528).withValues(alpha: 0.35),
        t.isDark ? const Color(0xFFF6C667) : const Color(0xFF8C5A08),
        Icons.warning_amber_rounded,
      ),
      AppAlertKind.success => (
        t.soft,
        t.accent.withValues(alpha: 0.28),
        t.accent,
        Icons.check_circle_outline_rounded,
      ),
      AppAlertKind.info => (
        t.soft,
        t.accent.withValues(alpha: 0.24),
        t.accent,
        Icons.info_outline_rounded,
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 18, color: fg),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: fg,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                ),
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(width: 6),
              TextButton(
                key: actionKey,
                style: TextButton.styleFrom(
                  foregroundColor: fg,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
            if (onDismiss != null) ...[
              const SizedBox(width: 2),
              IconButton(
                tooltip: 'Đóng thông báo',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 36,
                  height: 36,
                ),
                onPressed: onDismiss,
                icon: Icon(Icons.close_rounded, size: 17, color: fg),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
