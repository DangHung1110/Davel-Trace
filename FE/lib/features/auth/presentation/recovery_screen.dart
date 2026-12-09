import 'package:flutter/material.dart';

import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../application/auth_controller.dart';

class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen({
    super.key,
    required this.controller,
    this.cancelDeletion = false,
  });
  final AuthController controller;
  final bool cancelDeletion;

  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  final email = TextEditingController();
  final token = TextEditingController();
  final password = TextEditingController();
  bool requested = false;

  @override
  void dispose() {
    email.dispose();
    token.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (_, _) => Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: Text(
          widget.cancelDeletion ? 'Khôi phục tài khoản' : 'Khôi phục mật khẩu',
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
          children: [
            SurfaceCard(
              elevated: true,
              radius: 20,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconBadge(
                        icon: widget.cancelDeletion
                            ? Icons.restore_rounded
                            : Icons.lock_reset_rounded,
                        size: 42,
                        iconSize: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          requested
                              ? email.text.trim()
                              : (widget.cancelDeletion
                                    ? 'Hủy yêu cầu xóa tài khoản'
                                    : 'Đặt lại mật khẩu'),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!requested) ...[
                    Text(
                      widget.cancelDeletion
                          ? 'Nhập email của tài khoản đang chờ xóa.'
                          : 'Nhập email đăng nhập để nhận mã đặt lại mật khẩu.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.mail_outline_rounded),
                      ),
                    ),
                  ],
                  if (requested) ...[
                    Text(
                      widget.controller.message ??
                          'Hãy kiểm tra email để lấy mã khôi phục.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: token,
                      decoration: const InputDecoration(
                        labelText: 'Mã khôi phục',
                        prefixIcon: Icon(Icons.key_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (!widget.cancelDeletion)
                      TextField(
                        controller: password,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Mật khẩu mới',
                          prefixIcon: Icon(Icons.lock_outline_rounded),
                        ),
                      ),
                    if (widget.controller.developmentInboxEnabled) ...[
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: () async {
                          final value = await widget.controller
                              .loadDevelopmentToken(
                                widget.cancelDeletion
                                    ? 'cancel_deletion'
                                    : 'recover_password',
                              );
                          if (mounted && value != null) {
                            token.text = value;
                          }
                        },
                        child: const Text('Dùng mã thử'),
                      ),
                    ],
                  ],
                  if (widget.controller.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.errorSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        widget.controller.errorMessage!,
                        style: const TextStyle(
                          color: AppColors.error,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: widget.controller.busy
                        ? null
                        : () async {
                            if (!requested) {
                              if (email.text.trim().isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Nhập email của bạn.'),
                                  ),
                                );
                                return;
                              }
                              if (widget.cancelDeletion) {
                                await widget.controller.requestDeletionCancel(
                                  email.text,
                                );
                              } else {
                                await widget.controller.requestRecovery(
                                  email.text,
                                );
                              }
                              if (mounted &&
                                  widget.controller.errorMessage == null) {
                                setState(() => requested = true);
                              }
                            } else {
                              if (widget.cancelDeletion) {
                                await widget.controller.confirmDeletionCancel(
                                  token.text,
                                );
                              } else {
                                await widget.controller.resetPassword(
                                  token.text,
                                  password.text,
                                );
                              }
                              if (context.mounted &&
                                  widget.controller.errorMessage == null) {
                                Navigator.pop(context);
                              }
                            }
                          },
                    child: Text(
                      requested
                          ? (widget.cancelDeletion
                                ? 'Khôi phục tài khoản'
                                : 'Đổi mật khẩu')
                          : 'Gửi mã',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (requested)
              TextButton(
                onPressed: widget.controller.busy
                    ? null
                    : () => setState(() {
                        requested = false;
                        token.clear();
                        password.clear();
                      }),
                child: const Text('Dùng email khác'),
              )
            else if (!widget.cancelDeletion)
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => RecoveryScreen(
                      controller: widget.controller,
                      cancelDeletion: true,
                    ),
                  ),
                ),
                child: const Text('Khôi phục tài khoản đang chờ xóa'),
              ),
          ],
        ),
      ),
    ),
  );
}
