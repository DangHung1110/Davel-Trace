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

  @override
  void initState() {
    super.initState();
    sessions = widget.controller.repository.sessions();
  }

  Future<void> _revokeSession(IdentitySession item) async {
    final confirmed = await showDialog<bool>(
      context: context,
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
          sessions = widget.controller.repository.sessions();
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
                          onPressed: () => setState(
                            () => sessions = widget.controller.repository
                                .sessions(),
                          ),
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
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          void submit() {
            if (password.trim().isEmpty) {
              setDialogState(
                () => validationError = 'Vui lòng nhập mật khẩu để xác nhận.',
              );
              return;
            }
            Navigator.pop(context, password);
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
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Hủy'),
              ),
              FilledButton(
                style: destructive
                    ? FilledButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.error,
                        foregroundColor: Theme.of(context).colorScheme.onError,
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
