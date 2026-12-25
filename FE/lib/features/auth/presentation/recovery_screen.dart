import 'package:flutter/material.dart';

import '../application/auth_controller.dart';
import 'auth_page.dart';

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
  final _form = GlobalKey<FormState>();
  final email = TextEditingController();
  final token = TextEditingController();
  final password = TextEditingController();
  bool requested = false;
  bool hidePassword = true;

  @override
  void dispose() {
    email.dispose();
    token.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.controller.busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (!requested) {
      final cleaned = email.text.trim();
      if (widget.cancelDeletion) {
        await widget.controller.requestDeletionCancel(cleaned);
      } else {
        await widget.controller.requestRecovery(cleaned);
      }
      if (mounted && widget.controller.errorMessage == null) {
        setState(() => requested = true);
      }
    } else {
      final cleanedToken = token.text.trim();
      if (widget.cancelDeletion) {
        await widget.controller.confirmDeletionCancel(cleanedToken);
      } else {
        await widget.controller.resetPassword(cleanedToken, password.text);
      }
      if (mounted && widget.controller.errorMessage == null) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (_, _) => PopScope(
      canPop: !widget.controller.busy,
      child: AuthPage(
        title: widget.cancelDeletion
            ? 'Khôi phục tài khoản'
            : requested
            ? 'Đặt lại mật khẩu'
            : 'Quên mật khẩu?',
        subtitle: requested
            ? email.text.trim()
            : widget.cancelDeletion
            ? 'Nhập email của tài khoản đang chờ xóa.'
            : 'Nhập email đăng nhập để nhận mã đặt lại mật khẩu.',
        back: () {
          widget.controller.clearMessages();
          if (requested) {
            setState(() {
              requested = false;
              token.clear();
              password.clear();
            });
          } else {
            Navigator.pop(context);
          }
        },
        busy: widget.controller.busy,
        children: [
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!requested)
                  TextFormField(
                    controller: email,
                    autocorrect: false,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    validator: (value) {
                      final trimmed = (value ?? '').trim();
                      if (trimmed.isEmpty) return 'Nhập email của bạn.';
                      if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                          .hasMatch(trimmed)) {
                        return 'Nhập địa chỉ email hợp lệ.';
                      }
                      return null;
                    },
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                  ),
                if (requested) ...[
                  AuthAlertBanner(
                    message:
                        widget.controller.message ??
                        'Hãy kiểm tra email để lấy mã khôi phục.',
                    isError: false,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: token,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    textInputAction: widget.cancelDeletion
                        ? TextInputAction.done
                        : TextInputAction.next,
                    onFieldSubmitted:
                        widget.cancelDeletion ? (_) => _submit() : null,
                    validator: (value) {
                      final trimmed = (value ?? '').trim();
                      if (trimmed.isEmpty) return 'Nhập mã khôi phục từ email.';
                      if (trimmed.length < 6) {
                        return 'Mã khôi phục chưa đủ độ dài. Vui lòng dán nguyên mã từ email.';
                      }
                      return null;
                    },
                    decoration: const InputDecoration(
                      labelText: 'Mã khôi phục',
                      prefixIcon: Icon(Icons.key_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!widget.cancelDeletion)
                    TextFormField(
                      controller: password,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.newPassword],
                      obscureText: hidePassword,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      validator: (value) {
                        final text = value ?? '';
                        final length = text.runes.length;
                        if (length < 10 || length > 128) {
                          return 'Mật khẩu mới cần từ 10 đến 128 ký tự.';
                        }
                        if (!RegExp(r'[A-Za-z]').hasMatch(text) ||
                            !RegExp(r'\d').hasMatch(text)) {
                          return 'Mật khẩu mới cần chứa cả chữ cái và chữ số.';
                        }
                        return null;
                      },
                      decoration: InputDecoration(
                        labelText: 'Mật khẩu mới',
                        helperText: '10–128 ký tự, gồm cả chữ và số.',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          tooltip:
                              hidePassword ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                          onPressed: () =>
                              setState(() => hidePassword = !hidePassword),
                          icon: Icon(
                            hidePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                  if (widget.controller.developmentInboxEnabled) ...[
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: widget.controller.busy
                          ? null
                          : () async {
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
                  AuthAlertBanner(
                    message: widget.controller.errorMessage!,
                    isError: true,
                    onDismiss: widget.controller.clearMessages,
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: widget.controller.busy ? null : _submit,
                  child: Text(
                    widget.controller.busy
                        ? 'Đang xử lý…'
                        : requested
                        ? (widget.cancelDeletion
                              ? 'Khôi phục tài khoản'
                              : 'Đổi mật khẩu')
                        : 'Gửi mã',
                  ),
                ),
                const SizedBox(height: 8),
                if (requested)
                  TextButton(
                    onPressed: widget.controller.busy
                        ? null
                        : () {
                            widget.controller.clearMessages();
                            setState(() {
                              requested = false;
                              token.clear();
                              password.clear();
                            });
                          },
                    child: const Text('Dùng email khác'),
                  )
                else if (!widget.cancelDeletion)
                  TextButton(
                    onPressed: widget.controller.busy
                        ? null
                        : () {
                            widget.controller.clearMessages();
                            Navigator.of(context).push(
                              authSlideUpRoute<void>(
                                (_) => RecoveryScreen(
                                  controller: widget.controller,
                                  cancelDeletion: true,
                                ),
                              ),
                            );
                          },
                    child: const Text('Khôi phục tài khoản đang chờ xóa'),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
