import 'package:flutter/material.dart';

import '../application/auth_controller.dart';
import 'auth_page.dart';

class VerifyScreen extends StatefulWidget {
  const VerifyScreen({super.key, required this.controller});
  final AuthController controller;

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  final token = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    token.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.controller.busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await widget.controller.verify(token.text.trim());
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (_, _) => AuthPage(
      title: 'Xác nhận email',
      subtitle: widget.controller.pendingEmail ?? 'Kiểm tra hộp thư của bạn.',
      back: widget.controller.cancelVerification,
      busy: widget.controller.busy,
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthAlertBanner(
                message:
                    widget.controller.message ??
                    'Kiểm tra email ${widget.controller.pendingEmail ?? 'của bạn'} để lấy mã xác thực.',
                isError: false,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: token,
                autocorrect: false,
                autofillHints: const [AutofillHints.oneTimeCode],
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                validator: (value) {
                  final trimmed = (value ?? '').trim();
                  if (trimmed.isEmpty) return 'Nhập mã xác thực từ email.';
                  if (trimmed.length < 6) {
                    return 'Mã xác thực chưa đủ độ dài. Vui lòng dán nguyên mã từ email.';
                  }
                  return null;
                },
                decoration: const InputDecoration(
                  labelText: 'Mã xác thực',
                  prefixIcon: Icon(Icons.pin_outlined),
                ),
              ),
              if (widget.controller.developmentInboxEnabled) ...[
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: widget.controller.busy
                      ? null
                      : () async {
                          final value = await widget.controller
                              .loadDevelopmentToken('verify_email');
                          if (mounted && value != null) token.text = value;
                        },
                  child: const Text('Dùng mã thử'),
                ),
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
                  widget.controller.busy ? 'Đang xác thực…' : 'Xác thực',
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: widget.controller.busy
                    ? null
                    : () => widget.controller.resendVerification(),
                child: const Text('Gửi lại mã xác thực'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
