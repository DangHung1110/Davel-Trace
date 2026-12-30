import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/widgets/app_alerts.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../application/auth_controller.dart';
import '../domain/models.dart';

class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key, required this.controller});
  final AuthController controller;

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  List<IdentitySession>? _sessions;
  bool _loadingSessions = true;
  String? _sessionsError;
  final Set<String> _revoking = {};
  bool _revokingOthers = false;
  bool _showAllSessions = false;
  bool _currentSessionIsGoogle = false;

  bool get _isGoogleManagedAccount =>
      widget.controller.account?.googleLinked == true ||
      _currentSessionIsGoogle;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  @override
  void didUpdateWidget(covariant SecurityScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _currentSessionIsGoogle = false;
      _showAllSessions = false;
      _loadSessions();
    }
  }

  Future<void> _loadSessions({bool showSpinner = true}) async {
    if (showSpinner && mounted) {
      setState(() {
        _loadingSessions = true;
        _sessionsError = null;
      });
    }
    try {
      final list = await widget.controller.repository.sessions();
      final isGoogle = list.any(
        (s) => s.current && s.deviceLabel.toLowerCase().startsWith('google'),
      );
      if (!mounted) return;
      setState(() {
        _sessions = list;
        _loadingSessions = false;
        _sessionsError = null;
        _currentSessionIsGoogle = isGoogle;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingSessions = false;
        _sessionsError = 'Không tải được thiết bị đăng nhập.';
      });
    }
  }

  IconData _deviceIcon(IdentitySession item) {
    final kind = item.clientKind.toLowerCase();
    final label = item.deviceLabel.toLowerCase();
    if (kind == 'mobile' ||
        label.contains('android') ||
        label.contains('ios') ||
        label.contains('mobile')) {
      return Icons.phone_android_rounded;
    }
    if (kind == 'web' ||
        label.contains('web') ||
        label.contains('trình duyệt')) {
      return Icons.language_rounded;
    }
    return item.current ? Icons.phone_android_rounded : Icons.devices_rounded;
  }

  String _sessionSubtitle(IdentitySession item) {
    final ip = item.resolvedIp;
    final lastSeen = item.formatLastSeen();
    if (item.current) {
      return ip != null ? 'Thiết bị này · IP $ip' : 'Thiết bị này';
    }
    final parts = <String>[if (ip != null) 'IP $ip', ?lastSeen];
    return parts.isEmpty ? 'Phiên đăng nhập trước đó' : parts.join(' · ');
  }

  Future<void> _revokeSession(IdentitySession item) async {
    if (_revoking.contains(item.id) || _revokingOthers) return;
    final ip = item.resolvedIp;
    final detail = ip != null
        ? '${item.displayTitle} (IP $ip)'
        : item.displayTitle;
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đăng xuất thiết bị này?'),
        content: Text(
          'Phiên đăng nhập trên "$detail" sẽ kết thúc ngay lập tức.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.mvp3.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Đăng xuất thiết bị'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _revoking.add(item.id));
    try {
      await widget.controller.repository.revokeSession(item.id);
      if (!mounted) return;
      setState(() {
        _revoking.remove(item.id);
        _sessions = _sessions?.where((s) => s.id != item.id).toList();
      });
      showAppSuccess(context, 'Đã đăng xuất "$detail" khỏi tài khoản.');
      await _loadSessions(showSpinner: false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _revoking.remove(item.id));
      showAppError(context, 'Không thể đăng xuất thiết bị này. Hãy thử lại.');
    }
  }

  Future<void> _revokeAllOtherSessions(int otherCount) async {
    if (_revokingOthers || otherCount <= 0) return;
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đăng xuất tất cả thiết bị khác?'),
        content: Text(
          'Toàn bộ $otherCount phiên đăng nhập khác sẽ bị kết thúc ngay. Thiết bị hiện tại vẫn giữ nguyên trạng thái đăng nhập.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.mvp3.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Đăng xuất tất cả'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _revokingOthers = true);
    try {
      await widget.controller.repository.revokeOtherSessions();
      if (!mounted) return;
      setState(() {
        _revokingOthers = false;
        _sessions = _sessions?.where((s) => s.current).toList();
        _showAllSessions = false;
      });
      showAppSuccess(context, 'Đã đăng xuất tất cả thiết bị khác.');
      await _loadSessions(showSpinner: false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _revokingOthers = false);
      showAppError(
        context,
        'Không thể đăng xuất các thiết bị khác. Hãy thử lại.',
      );
    }
  }

  Widget _buildSessionsSection(Mvp3Tokens t) {
    if (_loadingSessions && _sessions == null) {
      return const SurfaceCard(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_sessionsError != null && _sessions == null) {
      return SurfaceCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_sessionsError!),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => _loadSessions(),
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }
    final list = _sessions ?? const <IdentitySession>[];
    if (list.isEmpty) {
      return const SurfaceCard(
        padding: EdgeInsets.all(16),
        child: Text('Chưa thấy thiết bị đăng nhập.'),
      );
    }
    final sorted = [
      ...list.where((s) => s.current),
      ...list.where((s) => !s.current),
    ];
    final otherCount = sorted.where((s) => !s.current).length;
    const collapsedLimit = 4;
    final visible = _showAllSessions || sorted.length <= collapsedLimit
        ? sorted
        : sorted.take(collapsedLimit).toList();
    final hiddenCount = sorted.length - visible.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupedSettingsCard(
          children: [
            for (final item in visible)
              GroupedActionRow(
                icon: _deviceIcon(item),
                iconBackground: item.current ? t.soft : t.ground,
                iconColor: item.current ? t.accent : t.muted,
                title: item.displayTitle,
                subtitle: _sessionSubtitle(item),
                showChevron: false,
                onTap:
                    item.current ||
                        _revoking.contains(item.id) ||
                        _revokingOthers
                    ? null
                    : () => _revokeSession(item),
                trailing: item.current
                    ? StatusPill(
                        label: 'Hiện tại',
                        background: t.soft,
                        foreground: t.accent,
                      )
                    : _revoking.contains(item.id)
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : IconButton(
                        key: Key('revoke-session-${item.id}'),
                        icon: Icon(Icons.logout_rounded, color: t.error),
                        tooltip: 'Đăng xuất thiết bị này',
                        onPressed: _revokingOthers
                            ? null
                            : () => _revokeSession(item),
                      ),
              ),
          ],
        ),
        if (hiddenCount > 0 ||
            (_showAllSessions && sorted.length > collapsedLimit))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('toggle-all-sessions-button'),
                onPressed: () =>
                    setState(() => _showAllSessions = !_showAllSessions),
                icon: Icon(
                  _showAllSessions
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 18,
                ),
                label: Text(
                  _showAllSessions
                      ? 'Thu gọn danh sách'
                      : 'Xem thêm $hiddenCount thiết bị khác',
                ),
              ),
            ),
          ),
        if (otherCount > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton.icon(
              key: const Key('revoke-other-sessions-button'),
              style: OutlinedButton.styleFrom(
                foregroundColor: t.error,
                side: BorderSide(color: t.error.withValues(alpha: 0.35)),
                backgroundColor: t.paper,
                minimumSize: const Size(0, 44),
              ),
              onPressed: _revokingOthers
                  ? null
                  : () => _revokeAllOtherSessions(otherCount),
              icon: _revokingOthers
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: t.error,
                      ),
                    )
                  : const Icon(Icons.devices_other_rounded, size: 18),
              label: Text('Đăng xuất tất cả thiết bị khác ($otherCount)'),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final t = context.mvp3;
      final sessionCount = _sessions?.length;
      return Scaffold(
        backgroundColor: t.ground,
        appBar: AppBar(title: const Text('Bảo mật và dữ liệu')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            if (widget.controller.errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: KeyedSubtree(
                  key: const Key('security-action-error'),
                  child: AppInlineAlert(
                    message: widget.controller.errorMessage!,
                    onDismiss: widget.controller.clearMessages,
                  ),
                ),
              ),
            SectionHeader(
              title: 'Thiết bị đang đăng nhập',
              subtitle: sessionCount != null
                  ? 'Tự động gộp theo thiết bị & địa chỉ IP · $sessionCount phiên hoạt động'
                  : 'Tự động gộp phiên trùng thiết bị & địa chỉ IP',
            ),
            const SizedBox(height: 10),
            _buildSessionsSection(t),
            const SizedBox(height: 22),
            const SectionHeader(title: 'Đăng nhập và mật khẩu'),
            const SizedBox(height: 10),
            GroupedSettingsCard(
              children: [
                if (_isGoogleManagedAccount)
                  GroupedActionRow(
                    key: const Key('security-google-password-note'),
                    icon: Icons.verified_user_outlined,
                    iconBackground: t.soft,
                    iconColor: t.accent,
                    title: 'Đăng nhập bằng Google',
                    subtitle: 'Mật khẩu được quản lý trực tiếp bởi tài khoản Google của bạn. Không cần mật khẩu riêng cho Davel Trace.',
                    showChevron: false,
                  )
                else
                  GroupedActionRow(
                    key: const Key('security-change-password-button'),
                    icon: Icons.lock_reset_rounded,
                    iconBackground: t.soft,
                    iconColor: t.accent,
                    title: 'Đổi mật khẩu',
                    subtitle: 'Cập nhật mật khẩu đăng nhập Davel Trace',
                    onTap: widget.controller.busy
                        ? null
                        : () => _openChangePassword(context),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            const SectionHeader(title: 'Dữ liệu cá nhân'),
            const SizedBox(height: 10),
            GroupedSettingsCard(
              children: [
                GroupedActionRow(
                  icon: Icons.download_rounded,
                  iconBackground: t.soft,
                  iconColor: t.accent,
                  title: 'Xuất dữ liệu của tôi',
                  subtitle: 'Tải bản sao dữ liệu hồ sơ và chuyến đi',
                  onTap: widget.controller.busy
                      ? null
                      : () => _createExport(context),
                ),
                GroupedActionRow(
                  key: const Key('security-logout-button'),
                  icon: Icons.logout_rounded,
                  iconBackground: t.ground,
                  iconColor: t.ink,
                  title: 'Đăng xuất',
                  subtitle: 'Kết thúc phiên trên thiết bị này',
                  onTap: widget.controller.busy
                      ? null
                      : () async {
                          await widget.controller.logout();
                          if (context.mounted) {
                            Navigator.of(context)
                                .popUntil((route) => route.isFirst);
                          }
                        },
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: t.error,
                  side: BorderSide(color: t.error.withValues(alpha: 0.35)),
                  backgroundColor: t.paper,
                ),
                onPressed: widget.controller.busy
                    ? null
                    : () => _confirmDeletion(context),
                icon: const Icon(Icons.delete_outline_rounded, size: 19),
                label: const Text('Yêu cầu xóa tài khoản'),
              ),
            ),
          ],
        ),
      );
    },
  );

  Future<void> _confirmDeletion(BuildContext context) async {
    final password = await _confirmWithPassword(
      context,
      title: 'Xóa tài khoản?',
      action: 'Xóa tài khoản',
      destructive: true,
      explanation: 'Bạn sẽ đăng xuất ngay. Có thể khôi phục trong 30 ngày.',
    );
    if (password != null && context.mounted) {
      await widget.controller.deleteAccount(password);
      if (context.mounted && widget.controller.errorMessage == null) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  Future<void> _openChangePassword(BuildContext context) async {
    var current = '';
    var next = '';
    var confirm = '';
    var obscureCurrent = true;
    var obscureNext = true;
    String? validationError;
    final submitted = await showDialog<(String, String)>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          void submit() {
            if (current.isEmpty) {
              setDialogState(
                () => validationError = 'Vui lòng nhập mật khẩu hiện tại.',
              );
              return;
            }
            if (next.length < 10 ||
                !RegExp(r'[A-Za-z]').hasMatch(next) ||
                !RegExp(r'\d').hasMatch(next)) {
              setDialogState(
                () => validationError =
                    'Mật khẩu mới cần ít nhất 10 ký tự gồm cả chữ và số.',
              );
              return;
            }
            if (next != confirm) {
              setDialogState(
                () => validationError = 'Mật khẩu xác nhận chưa khớp.',
              );
              return;
            }
            if (next == current) {
              setDialogState(
                () => validationError = 'Mật khẩu mới phải khác mật khẩu cũ.',
              );
              return;
            }
            Navigator.pop(dialogContext, (current, next));
          }

          return AlertDialog(
            scrollable: true,
            title: const Text('Đổi mật khẩu'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('change-password-current'),
                  autofocus: true,
                  obscureText: obscureCurrent,
                  onChanged: (v) {
                    current = v;
                    if (validationError != null) {
                      setDialogState(() => validationError = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu hiện tại',
                    suffixIcon: IconButton(
                      tooltip: obscureCurrent ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                      onPressed: () => setDialogState(
                        () => obscureCurrent = !obscureCurrent,
                      ),
                      icon: Icon(
                        obscureCurrent
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('change-password-new'),
                  obscureText: obscureNext,
                  onChanged: (v) {
                    next = v;
                    if (validationError != null) {
                      setDialogState(() => validationError = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu mới (10+ ký tự, chữ và số)',
                    suffixIcon: IconButton(
                      tooltip: obscureNext ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                      onPressed: () =>
                          setDialogState(() => obscureNext = !obscureNext),
                      icon: Icon(
                        obscureNext
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('change-password-confirm'),
                  obscureText: obscureNext,
                  onChanged: (v) {
                    confirm = v;
                    if (validationError != null) {
                      setDialogState(() => validationError = null);
                    }
                  },
                  onSubmitted: (_) => submit(),
                  decoration: InputDecoration(
                    labelText: 'Nhập lại mật khẩu mới',
                    errorText: validationError,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Hủy'),
              ),
              FilledButton(
                key: const Key('change-password-submit'),
                onPressed: submit,
                child: const Text('Cập nhật mật khẩu'),
              ),
            ],
          );
        },
      ),
    );
    if (submitted == null || !context.mounted) return;
    final ok = await widget.controller.changePassword(
      submitted.$1,
      submitted.$2,
    );
    if (!context.mounted) return;
    if (ok) {
      showAppSuccess(context, 'Đã cập nhật mật khẩu thành công.');
    } else if (widget.controller.errorMessage != null) {
      showAppError(context, widget.controller.errorMessage!);
    }
  }

  Future<String?> _confirmWithPassword(
    BuildContext context, {
    required String title,
    required String action,
    String? explanation,
    bool destructive = false,
  }) {
    var password = '';
    var obscure = true;
    String? validationError;
    return showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          void submit() {
            if (password.trim().isEmpty) {
              setDialogState(
                () => validationError = 'Vui lòng nhập mật khẩu để xác nhận.',
              );
              return;
            }
            Navigator.pop(dialogContext, password);
          }

          return AlertDialog(
            scrollable: true,
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (explanation != null) ...[
                  Text(explanation),
                  const SizedBox(height: 12),
                ],
                TextField(
                  autofocus: true,
                  onChanged: (value) {
                    password = value;
                    if (validationError != null) {
                      setDialogState(() => validationError = null);
                    }
                  },
                  onSubmitted: (_) => submit(),
                  obscureText: obscure,
                  decoration: InputDecoration(
                    labelText: 'Nhập mật khẩu để xác nhận',
                    errorText: validationError,
                    suffixIcon: IconButton(
                      tooltip: obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                      onPressed: () => setDialogState(() => obscure = !obscure),
                      icon: Icon(
                        obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Nếu bạn dùng Google và chưa có mật khẩu Davel Trace, chọn Quên mật khẩu ở màn hình đăng nhập để đặt mật khẩu.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Hủy'),
              ),
              FilledButton(
                style: destructive
                    ? FilledButton.styleFrom(
                        backgroundColor: Theme.of(ctx).colorScheme.error,
                        foregroundColor: Theme.of(ctx).colorScheme.onError,
                      )
                    : null,
                onPressed: submit,
                child: Text(action),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _createExport(BuildContext context) async {
    final password = await _confirmWithPassword(
      context,
      title: 'Xuất dữ liệu tài khoản',
      action: 'Chuẩn bị dữ liệu',
    );
    if (password == null || !context.mounted) return;
    final result = await widget.controller.createExport(password);
    if (!context.mounted || result == null) return;
    final portableJson = const JsonEncoder.withIndent('  ')
        .convert(result['payload']);
    final copied = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Bản xuất đã sẵn sàng'),
        content: const Text('Sao chép bản dữ liệu để lưu vào nơi bạn chọn.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Đóng'),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: portableJson));
              if (dialogContext.mounted) Navigator.pop(dialogContext, true);
            },
            child: const Text('Sao chép dữ liệu'),
          ),
        ],
      ),
    );
    if (copied == true && context.mounted) {
      showAppSuccess(
        context,
        'Đã sao chép bản dữ liệu cá nhân vào bộ nhớ tạm.',
      );
    }
  }
}
