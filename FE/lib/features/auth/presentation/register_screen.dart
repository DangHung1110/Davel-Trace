import 'package:flutter/material.dart';

import '../application/auth_controller.dart';
import 'auth_page.dart';
import 'google_continue_button.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    super.key,
    required this.controller,
    this.onOpenSignIn,
  });
  final AuthController controller;
  final VoidCallback? onOpenSignIn;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  final confirm = TextEditingController();
  bool accepted = false;
  bool hidePassword = true;
  String? _termsError;

  @override
  void initState() {
    super.initState();
    if (!widget.controller.googleAvailable) {
      widget.controller.refreshCapabilities();
    }
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.controller.busy) return;
    final valid = form.currentState!.validate();
    if (!accepted) {
      setState(
        () => _termsError =
            'Vui lòng đồng ý với điều khoản sử dụng trước khi tạo tài khoản.',
      );
      return;
    }
    if (!valid) return;
    setState(() => _termsError = null);
    FocusScope.of(context).unfocus();
    await widget.controller.register(email.text.trim(), password.text);
    if (mounted &&
        widget.controller.status == AuthStatus.verificationRequired) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (_, _) => PopScope(
      canPop: !widget.controller.busy,
      child: AuthPage(
        title: 'Tạo tài khoản',
        subtitle: 'Lưu lịch trình và cùng bạn bè lên kế hoạch cho chuyến đi.',
        back: () {
          widget.controller.clearMessages();
          Navigator.pop(context);
        },
        busy: widget.controller.busy,
        children: [
          AutofillGroup(
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.controller.errorMessage != null) ...[
                    AuthAlertBanner(
                      message: widget.controller.errorMessage!,
                      isError: true,
                      onDismiss: widget.controller.clearMessages,
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (widget.controller.googleAvailable) ...[
                    GoogleContinueButton(
                      controller: widget.controller,
                      onAuthenticated: () {
                        if (mounted) {
                          Navigator.of(
                            context,
                          ).popUntil((route) => route.isFirst);
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Expanded(child: Divider()),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            'hoặc bằng email',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        const Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextFormField(
                    controller: email,
                    autocorrect: false,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                    validator: (value) =>
                        RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                            .hasMatch((value ?? '').trim())
                        ? null
                        : 'Nhập địa chỉ email hợp lệ.',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: password,
                    obscureText: hidePassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: InputDecoration(
                      labelText: 'Mật khẩu',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      helperText: '10–128 ký tự, gồm cả chữ và số.',
                      helperMaxLines: 2,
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
                    validator: (value) {
                      final text = value ?? '';
                      final length = text.runes.length;
                      if (length < 10 || length > 128) {
                        return 'Mật khẩu cần từ 10 đến 128 ký tự.';
                      }
                      if (!RegExp(r'[A-Za-z]').hasMatch(text) ||
                          !RegExp(r'\d').hasMatch(text)) {
                        return 'Mật khẩu cần chứa cả chữ cái và chữ số.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: confirm,
                    obscureText: hidePassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'Nhập lại mật khẩu',
                      prefixIcon: Icon(Icons.lock_reset_rounded),
                    ),
                    validator: (value) =>
                        value != password.text ? 'Hai mật khẩu chưa khớp.' : null,
                  ),
                  const SizedBox(height: 6),
                  CheckboxListTile(
                    value: accepted,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: widget.controller.busy
                        ? null
                        : (value) => setState(() {
                            accepted = value ?? false;
                            if (accepted) _termsError = null;
                          }),
                    title: Text(
                      'Tôi đồng ý với điều khoản sử dụng Davel Trace.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  if (_termsError != null) ...[
                    const SizedBox(height: 6),
                    AuthAlertBanner(
                      message: _termsError!,
                      isError: true,
                      onDismiss: () => setState(() => _termsError = null),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: widget.controller.busy ? null : _submit,
                    child: Text(
                      widget.controller.busy
                          ? 'Đang tạo tài khoản…'
                          : 'Tạo tài khoản',
                    ),
                  ),
                  if (widget.onOpenSignIn != null) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('Đã có tài khoản?'),
                        TextButton(
                          onPressed: widget.controller.busy
                              ? null
                              : widget.onOpenSignIn,
                          child: const Text('Đăng nhập'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
