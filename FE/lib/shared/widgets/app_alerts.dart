import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

enum AppAlertKind { info, success, warning, error }

OverlayEntry? _activeAlertEntry;

void _removeActiveAlert() {
  final entry = _activeAlertEntry;
  _activeAlertEntry = null;
  if (entry != null && entry.mounted) {
    entry.remove();
  }
}

void showAppAlert(
  BuildContext context,
  String message, {
  String? title,
  IconData? icon,
  AppAlertKind kind = AppAlertKind.info,
  Duration duration = const Duration(milliseconds: 3200),
}) {
  final trimmed = message.trim();
  final trimmedTitle = title?.trim();
  if (trimmed.isEmpty && (trimmedTitle == null || trimmedTitle.isEmpty)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final t = context.mvp3;
  final (bg, fg, defaultIcon) = switch (kind) {
    AppAlertKind.success => (
      t.isDark ? const Color(0xFF123D31) : const Color(0xFF0A6852),
      Colors.white,
      Icons.check_circle_rounded,
    ),
    AppAlertKind.error => (
      t.isDark ? const Color(0xFF5A1D22) : const Color(0xFFC23039),
      Colors.white,
      Icons.error_outline_rounded,
    ),
    AppAlertKind.warning => (
      t.isDark ? const Color(0xFF4A3614) : const Color(0xFF915B07),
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
      title: trimmedTitle,
      message: trimmed,
      background: bg,
      foreground: fg,
      icon: icon ?? defaultIcon,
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

void showArrivalAlert(
  BuildContext context, {
  required String placeName,
  String? detail,
  Duration duration = const Duration(milliseconds: 3400),
}) {
  showAppAlert(
    context,
    detail?.trim().isNotEmpty == true
        ? detail!.trim()
        : 'Đang dừng tham quan theo lịch trình.',
    title: 'Đã đến: $placeName',
    icon: Icons.location_on_rounded,
    kind: AppAlertKind.success,
    duration: duration,
  );
}

class _TopAppAlertToast extends StatefulWidget {
  const _TopAppAlertToast({
    this.title,
    required this.message,
    required this.background,
    required this.foreground,
    required this.icon,
    required this.duration,
    required this.onDismissed,
  });

  final String? title;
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
    duration: const Duration(milliseconds: 240),
    reverseDuration: const Duration(milliseconds: 190),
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
      left: 14,
      right: 14,
      child: IgnorePointer(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, -0.45),
                end: Offset.zero,
              ).animate(curve),
              child: FadeTransition(
                opacity: curve,
                child: Semantics(
                  liveRegion: true,
                  child: Material(
                    color: widget.background,
                    elevation: 8,
                    shadowColor: Colors.black38,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                      child: Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: widget.foreground.withValues(alpha: 0.16),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              widget.icon,
                              color: widget.foreground,
                              size: 17,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (widget.title != null &&
                                    widget.title!.isNotEmpty)
                                  Text(
                                    widget.title!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: widget.foreground,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      height: 1.25,
                                    ),
                                  ),
                                if (widget.message.isNotEmpty)
                                  Text(
                                    widget.message,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: widget.title != null
                                          ? widget.foreground.withValues(
                                              alpha: 0.88,
                                            )
                                          : widget.foreground,
                                      fontSize: widget.title != null
                                          ? 12.5
                                          : 13.5,
                                      fontWeight: FontWeight.w500,
                                      height: 1.35,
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
            ),
          ),
        ),
      ),
    );
  }
}

void showAppSuccess(BuildContext context, String message) => showAppAlert(
  context,
  message,
  kind: AppAlertKind.success,
  duration: const Duration(milliseconds: 3000),
);

void showAppError(BuildContext context, String message) => showAppAlert(
  context,
  message,
  kind: AppAlertKind.error,
  duration: const Duration(milliseconds: 4200),
);

void showAppInfo(BuildContext context, String message) => showAppAlert(
  context,
  message,
  kind: AppAlertKind.info,
  duration: const Duration(milliseconds: 3000),
);

/// Compact, dark-mode-safe inline alert banner for forms and panels.
/// When [autoDismissAfter] is provided, fires [onDismiss] cleanly after timeout.
class AppInlineAlert extends StatefulWidget {
  const AppInlineAlert({
    super.key,
    required this.message,
    this.kind = AppAlertKind.error,
    this.onDismiss,
    this.actionLabel,
    this.actionKey,
    this.onAction,
    this.autoDismissAfter,
  });

  final String message;
  final AppAlertKind kind;
  final VoidCallback? onDismiss;
  final String? actionLabel;
  final Key? actionKey;
  final VoidCallback? onAction;
  final Duration? autoDismissAfter;

  @override
  State<AppInlineAlert> createState() => _AppInlineAlertState();
}

class _AppInlineAlertState extends State<AppInlineAlert> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _scheduleAutoDismiss();
  }

  @override
  void didUpdateWidget(covariant AppInlineAlert oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message != widget.message ||
        oldWidget.autoDismissAfter != widget.autoDismissAfter) {
      _timer?.cancel();
      _scheduleAutoDismiss();
    }
  }

  void _scheduleAutoDismiss() {
    final delay = widget.autoDismissAfter;
    final dismiss = widget.onDismiss;
    if (delay == null || dismiss == null) return;
    _timer = Timer(delay, () {
      if (mounted) dismiss();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final (bg, border, fg, icon) = switch (widget.kind) {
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
                widget.message,
                style: TextStyle(
                  color: fg,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                ),
              ),
            ),
            if (widget.actionLabel != null && widget.onAction != null) ...[
              const SizedBox(width: 6),
              TextButton(
                key: widget.actionKey,
                style: TextButton.styleFrom(
                  foregroundColor: fg,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: widget.onAction,
                child: Text(widget.actionLabel!),
              ),
            ],
            if (widget.onDismiss != null) ...[
              const SizedBox(width: 2),
              IconButton(
                tooltip: 'Đóng thông báo',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 36,
                  height: 36,
                ),
                onPressed: widget.onDismiss,
                icon: Icon(Icons.close_rounded, size: 17, color: fg),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
