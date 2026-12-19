import 'package:flutter/material.dart';

import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../application/auth_controller.dart';
import 'google_continue_button.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.controller});
  final AuthController controller;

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

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!accepted || widget.controller.busy || !form.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    await widget.controller.register(email.text.trim(), password.text);
    if (mounted &&
        widget.controller.status == AuthStatus.verificationRequired) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (_, _) => Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Tạo tài khoản')),
      body: SafeArea(
        child: AutofillGroup(
          child: Form(
            key: form,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Bắt đầu hành trình Đà Nẵng',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Lưu lịch trình, chia sẻ chuyến nhóm và đồng bộ trên mọi thiết bị.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  SurfaceCard(
                    elevated: true,
                    radius: 20,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (widget.controller.googleAvailable) ...[
                          GoogleContinueButton(
                            controller: widget.controller,
                            onAuthenticated: () {
                              if (ModalRoute.of(context)?.isCurrent == true) {
                                Navigator.of(context).pop();
                              }
                            },
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              const Expanded(child: Divider()),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Text(
                                  'hoặc bằng email',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                              const Expanded(child: Divider()),
                            ],
                          ),
                          const SizedBox(height: 14),
                        ] else ...[
                          Text(
                            'Tạo tài khoản bằng email',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextFormField(
                          controller: email,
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
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.newPassword],
                          decoration: InputDecoration(
                            labelText: 'Mật khẩu',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            helperText: '10–128 ký tự, có chữ và số.',
                            helperMaxLines: 2,
                            suffixIcon: IconButton(
                              tooltip: hidePassword
                                  ? 'Hiện mật khẩu'
                                  : 'Ẩn mật khẩu',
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
                            final length = (value ?? '').runes.length;
                            return length < 10 || length > 128
                                ? 'Mật khẩu cần từ 10 đến 128 ký tự.'
                                : null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: confirm,
                          obscureText: hidePassword,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(),
                          decoration: const InputDecoration(
                            labelText: 'Nhập lại mật khẩu',
                            prefixIcon: Icon(Icons.lock_reset_rounded),
                          ),
                          validator: (value) => value != password.text
                              ? 'Hai mật khẩu chưa khớp.'
                              : null,
                        ),
                        const SizedBox(height: 6),
                        CheckboxListTile(
                          value: accepted,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          onChanged: widget.controller.busy
                              ? null
                              : (value) =>
                                    setState(() => accepted = value ?? false),
                          title: Text(
                            'Tôi đồng ý với điều khoản sử dụng Davel Trace cho bản demo học tập.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.ink),
                          ),
                        ),
                        if (widget.controller.errorMessage != null) ...[
                          const SizedBox(height: 8),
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
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: !accepted || widget.controller.busy
                              ? null
                              : _submit,
                          child: Text(
                            widget.controller.busy
                                ? 'Đang tạo tài khoản…'
                                : 'Tạo tài khoản',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
