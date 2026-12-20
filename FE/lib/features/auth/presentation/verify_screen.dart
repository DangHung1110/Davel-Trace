import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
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

  @override
  void dispose() {
    token.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AuthPage(
    title: 'Xác nhận email',
    subtitle: widget.controller.pendingEmail ?? 'Kiểm tra hộp thư của bạn.',
    children: [
      Text(
        widget.controller.message ??
            'Kiểm tra email ${widget.controller.pendingEmail ?? 'của bạn'} để lấy mã xác thực.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const SizedBox(height: 16),
      TextField(
        controller: token,
        autofillHints: const [AutofillHints.oneTimeCode],
        decoration: const InputDecoration(
          labelText: 'Mã xác thực',
          prefixIcon: Icon(Icons.pin_outlined),
        ),
      ),
      if (widget.controller.developmentInboxEnabled) ...[
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () async {
            final value = await widget.controller.loadDevelopmentToken(
              'verify_email',
            );
            if (mounted && value != null) token.text = value;
          },
          child: const Text('Dùng mã thử'),
        ),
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
            : () => widget.controller.verify(token.text),
        child: const Text('Xác thực'),
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: widget.controller.busy
            ? null
            : () async {
                await widget.controller.resendVerification();
                if (mounted) setState(() {});
              },
        child: const Text('Gửi lại mã xác thực'),
      ),
    ],
  );
}
