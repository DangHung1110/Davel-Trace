import 'dart:async';

import 'package:flutter/material.dart';

import '../application/auth_controller.dart';
import 'auth_page.dart';

class GoogleContinueButton extends StatelessWidget {
  const GoogleContinueButton({
    super.key,
    required this.controller,
    this.onAuthenticated,
  });

  final AuthController controller;
  final VoidCallback? onAuthenticated;

  Future<void> _login(BuildContext context) async {
    await controller.loginWithGoogle();
    if (context.mounted && controller.status == AuthStatus.authenticated) {
      onAuthenticated?.call();
    }
  }

  void _showConsent(BuildContext context) {
    Navigator.of(context).push(
      authSlideUpRoute<void>(
        (page) => AuthPage(
          title: 'Tiếp tục bằng Google',
          subtitle: 'Đăng nhập bằng email Google của bạn.',
          back: () => Navigator.pop(page),
          busy: controller.busy,
          children: [
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.account_circle_outlined),
              title: Text('Tài khoản Google'),
              subtitle: Text(
                'Nếu đây là lần đầu, Davel Trace sẽ tạo tài khoản bằng email Google của bạn.',
              ),
            ),
            const Divider(height: 24),
            const Text(
              'Khi tiếp tục, bạn đồng ý với điều khoản sử dụng Davel Trace.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: controller.busy
                  ? null
                  : () {
                      Navigator.pop(page);
                      // Preserve user activation for the browser sign-in popup.
                      unawaited(_login(context));
                    },
              child: const Text('Đồng ý và tiếp tục'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(page),
              child: const Text('Quay lại'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!controller.googleAvailable) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Google tạm thời chưa khả dụng. Bạn có thể dùng email.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            TextButton.icon(
              onPressed: controller.busy
                  ? null
                  : () => unawaited(controller.refreshCapabilities()),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Kiểm tra lại Google'),
            ),
          ],
        ),
      );
    }
    return OutlinedButton.icon(
      onPressed: controller.busy ? null : () => _showConsent(context),
      icon: const Icon(Icons.account_circle_outlined),
      label: const Text('Tiếp tục bằng Google'),
    );
  }
}
