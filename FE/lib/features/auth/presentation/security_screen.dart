import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  @override
  void initState() {
    super.initState();
    sessions = widget.controller.repository.sessions();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) => Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Bảo mật và dữ liệu')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          if (widget.controller.errorMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: SurfaceCard(
                color: AppColors.errorSoft,
                borderColor: const Color(0xFFFECDD3),
                padding: const EdgeInsets.all(12),
                child: Text(
                  widget.controller.errorMessage!,
                  key: const Key('security-action-error'),
                  style: const TextStyle(
                    color: AppColors.error,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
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
                      iconBackground: item.current
                          ? AppColors.successSoft
                          : AppColors.surfaceLow,
                      iconColor: item.current
                          ? AppColors.success
                          : AppColors.muted,
                      title: item.deviceLabel,
                      subtitle: item.current ? 'Thiết bị này' : null,
                      showChevron: false,
                      trailing: item.current
                          ? const StatusPill(
                              label: 'Hiện tại',
                              background: AppColors.successSoft,
                              foreground: AppColors.success,
                            )
                          : IconButton(
                              icon: const Icon(
                                Icons.logout_rounded,
                                color: AppColors.error,
                              ),
                              tooltip: 'Đăng xuất thiết bị này',
                              onPressed: () async {
                                try {
                                  await widget.controller.repository
                                      .revokeSession(item.id);
                                  if (mounted) {
                                    setState(
                                      () => sessions = widget
                                          .controller
                                          .repository
                                          .sessions(),
                                    );
                                  }
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Không thể đăng xuất thiết bị này. Hãy thử lại.',
                                        ),
                                      ),
                                    );
                                  }
                                }
                              },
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
                iconBackground: AppColors.sand,
                iconColor: AppColors.primary,
                title: 'Xuất dữ liệu của tôi',
                subtitle: 'Tải bản sao dữ liệu hồ sơ và chuyến đi',
                onTap: widget.controller.busy
                    ? null
                    : () => _createExport(context),
              ),
              GroupedActionRow(
                key: const Key('security-logout-button'),
                icon: Icons.logout_rounded,
                iconBackground: AppColors.surfaceLow,
                iconColor: AppColors.ink,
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
                foregroundColor: AppColors.error,
                side: const BorderSide(color: Color(0xFFFECDD3)),
                backgroundColor: AppColors.surface,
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
    ),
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
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (explanation != null) ...[
              Text(explanation),
              const SizedBox(height: 12),
            ],
            TextField(
              onChanged: (value) => password = value,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Nhập mật khẩu để xác nhận',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Nếu bạn dùng Google và chưa có mật khẩu Davel Trace, chọn Quên mật khẩu ở màn hình đăng nhập để đặt mật khẩu.',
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
            onPressed: () {
              if (password.isNotEmpty) Navigator.pop(context, password);
            },
            child: Text(action),
          ),
        ],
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
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bản xuất đã sẵn sàng'),
        content: const Text('Sao chép bản dữ liệu để lưu vào nơi bạn chọn.'),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: portableJson));
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Sao chép dữ liệu'),
          ),
        ],
      ),
    );
  }
}
