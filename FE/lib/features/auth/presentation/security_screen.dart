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
  late Future<List<IdentitySession>> sessions;
  final Set<String> _revoking = {};
  bool _currentSessionIsGoogle = false;

  bool get _isGoogleManagedAccount =>
      widget.controller.account?.googleLinked == true ||
      _currentSessionIsGoogle;

  @override
  void initState() {
    super.initState();
    sessions = _loadSessions();
  }

  @override
  void didUpdateWidget(covariant SecurityScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _currentSessionIsGoogle = false;
      sessions = _loadSessions();
    }
  }

  Future<List<IdentitySession>> _loadSessions() async {
    final list = await widget.controller.repository.sessions();
    final isGoogle = list.any(
      (s) => s.current && s.deviceLabel.toLowerCase().startsWith('google'),
    );
    if (mounted && isGoogle != _currentSessionIsGoogle) {
      setState(() => _currentSessionIsGoogle = isGoogle);
    }
    return list;
  }

  Future<void> _revokeSession(IdentitySession item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đăng xuất thiết bị này?'),
        content: Text(
          'Phiên đăng nhập trên "${item.deviceLabel}" sẽ kết thúc ngay lập tức.',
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
      if (mounted) {
        setState(() {
          _revoking.remove(item.id);
          sessions = _loadSessions();
        });
        showAppSuccess(context, 'Đã đăng xuất thiết bị khỏi tài khoản.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _revoking.remove(item.id));
        showAppError(
          context,
          'Không thể đăng xuất thiết bị này. Hãy thử lại.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final t = context.mvp3;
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
            const SectionHeader(title: 'Thiết bị đang đăng nhập'),
            const SizedBox(height: 10),
            FutureBuilder<List<IdentitySession>>(
              future: sessions,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return SurfaceCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Không tải được thiết bị đăng nhập.'),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: () =>
                              setState(() => sessions = _loadSessions()),
                          child: const Text('Thử lại'),
                        ),
                      ],
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const SurfaceCard(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.data!.isEmpty) {
                  return const SurfaceCard(
                    padding: EdgeInsets.all(16),
                    child: Text('Chưa thấy thiết bị đăng nhập.'),
                  );
                }
                return GroupedSettingsCard(
                  children: [
                    for (final item in snapshot.data!)
                      GroupedActionRow(
                        icon: item.current
                            ? Icons.phone_android_rounded
                            : Icons.devices_rounded,
                        iconBackground: item.current ? t.soft : t.ground,
                        iconColor: item.current ? t.accent : t.muted,
                        title: item.deviceLabel,
                        subtitle: item.current ? 'Thiết bị này' : null,
                        showChevron: false,
                        trailing: item.current
                            ? StatusPill(
                                label: 'Hiện tại',
                                background: t.soft,
                                foreground: t.accent,
                              )
                            : IconButton(
                                icon: Icon(
                                  Icons.logout_rounded,
                                  color: t.error,
                                ),
                                tooltip: 'Đăng xuất thiết bị này',
                                onPressed: _revoking.contains(item.id)
                                    ? null
                                    : () => _revokeSession(item),
                              ),
                      ),
                  ],
                );
              },
            ),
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
                    subtitle:
                        'Mật khẩu được quản lý trực tiếp bởi tài khoản Google của bạn. Không cần mật khẩu riêng cho Davel Trace.',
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
                      onPressed: () =>
                          setDialogState(() => obscure = !obscure),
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
    final portableJson = const JsonEncoder.withIndent(
      '  ',
    ).convert(result['payload']);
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
      showAppSuccess(context, 'Đã sao chép bản dữ liệu cá nhân vào bộ nhớ tạm.');
    }
  }
}
