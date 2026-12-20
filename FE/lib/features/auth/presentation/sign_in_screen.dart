import 'dart:async';

import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../application/auth_controller.dart';
import 'google_continue_button.dart';
import 'recovery_screen.dart';
import 'register_screen.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.controller});
  final AuthController controller;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool obscure = true;

  void _openRecovery() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecoveryScreen(controller: widget.controller),
      ),
    );
  }

  void _login() {
    if (widget.controller.busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    unawaited(widget.controller.login(email.text.trim(), password.text));
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  static const _sea = Color(0xff006954);
  static const _mint = Color(0xffadf3d5);
  static const _illustration = 'assets/images/travel-kit.png';
  late bool _showForm =
      widget.controller.message != null ||
      widget.controller.errorMessage != null;

  void _back() {
    if (widget.controller.busy) return;
    FocusScope.of(context).unfocus();
    password.clear();
    setState(() {
      obscure = true;
      _showForm = false;
    });
  }

  void _register() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegisterScreen(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_showForm,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _showForm) _back();
      },
      child: Scaffold(
        backgroundColor: _sea,
        body: SafeArea(
          bottom: !_showForm,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: LayoutBuilder(
                builder: (context, size) {
                  return SingleChildScrollView(
                    key: ValueKey(_showForm),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: size.maxHeight),
                      child: _showForm ? _credentials(context) : _welcome(size),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _wordmark(double size) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Transform.rotate(
          angle: .65,
          child: Icon(Icons.navigation_rounded, color: _mint, size: size),
        ),
        SizedBox(width: size * .18),
        Text(
          'Davel Trace',
          style: TextStyle(
            fontSize: size,
            color: Colors.white,
            fontWeight: FontWeight.w700,
            letterSpacing: -size * .04,
            height: 1.25,
          ),
        ),
      ],
    ),
  );

  Widget _welcome(BoxConstraints size) {
    final artSize = (size.maxHeight * .39).clamp(0.0, size.maxWidth * .84);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                side: const BorderSide(color: Color(0x66ffffff)),
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.map_outlined, size: 17),
              label: const Text('Xem thử chuyến đi mẫu'),
              onPressed: widget.controller.continueDemo,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: [
                _wordmark(40),
                const SizedBox(height: 8),
                const Text(
                  'Lên lịch khám phá Đà Nẵng',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xffd8f3e8), fontSize: 15),
                ),
                const SizedBox(height: 32),
                Image.asset(
                  _illustration,
                  height: artSize,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: _sea,
                  shape: const StadiumBorder(),
                  minimumSize: const Size(0, 56),
                ),
                onPressed: _register,
                child: const Text('Tạo tài khoản'),
              ),
              const SizedBox(height: 10),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 52),
                ),
                onPressed: () => setState(() => _showForm = true),
                child: const Text('Đăng nhập'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _credentials(BuildContext context) {
    final busy = widget.controller.busy;
    final theme = Theme.of(context);
    return IntrinsicHeight(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 20, 12),
            child: Row(
              children: [
                IconButton(
                  onPressed: busy ? null : _back,
                  tooltip: 'Quay lại',
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _wordmark(22),
                  ),
                ),
                Image.asset(
                  _illustration,
                  width: 84,
                  height: 98,
                  excludeFromSemantics: true,
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(24, 30, 24, 18),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
              ),
              child: SafeArea(
                top: false,
                child: Theme(
                  data: theme.copyWith(
                    colorScheme: theme.colorScheme.copyWith(primary: _sea),
                    textButtonTheme: TextButtonThemeData(
                      style: TextButton.styleFrom(foregroundColor: _sea),
                    ),
                    outlinedButtonTheme: OutlinedButtonThemeData(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 52),
                        foregroundColor: _sea,
                        shape: const StadiumBorder(),
                      ),
                    ),
                    inputDecorationTheme: theme.inputDecorationTheme.copyWith(
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: _sea, width: 2),
                      ),
                    ),
                  ),
                  child: AutofillGroup(
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Chào bạn trở lại',
                            style: TextStyle(
                              fontSize: 28,
                              color: Color(0xff102c3a),
                              fontWeight: FontWeight.w700,
                              letterSpacing: -.9,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Đăng nhập để mở lịch trình của bạn.',
                            style: TextStyle(
                              color: Color(0xff516772),
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 28),
                          TextFormField(
                            controller: email,
                            autocorrect: false,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.email],
                            validator: (value) => (value ?? '').trim().isEmpty
                                ? 'Nhập email của bạn.'
                                : null,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              prefixIcon: Icon(Icons.mail_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: password,
                            obscureText: obscure,
                            autocorrect: false,
                            enableSuggestions: false,
                            autofillHints: const [AutofillHints.password],
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _login(),
                            validator: (value) => (value ?? '').isEmpty
                                ? 'Nhập mật khẩu của bạn.'
                                : null,
                            decoration: InputDecoration(
                              labelText: 'Mật khẩu',
                              prefixIcon: const Icon(
                                Icons.lock_outline_rounded,
                              ),
                              suffixIcon: IconButton(
                                tooltip: obscure
                                    ? 'Hiện mật khẩu'
                                    : 'Ẩn mật khẩu',
                                onPressed: () =>
                                    setState(() => obscure = !obscure),
                                icon: Icon(
                                  obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                          if (widget.controller.errorMessage != null) ...[
                            const SizedBox(height: 12),
                            _AuthBanner(
                              message: widget.controller.errorMessage!,
                              isError: true,
                            ),
                          ],
                          if (widget.controller.message != null) ...[
                            const SizedBox(height: 12),
                            _AuthBanner(
                              message: widget.controller.message!,
                              isError: false,
                            ),
                          ],

                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: busy ? null : _openRecovery,
                              child: const Text('Quên mật khẩu?'),
                            ),
                          ),
                          const SizedBox(height: 8),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: _sea,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 56),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: busy ? null : _login,
                            child: Text(busy ? 'Đang xử lý…' : 'Đăng nhập'),
                          ),
                          if (widget.controller.googlePlatformAvailable) ...[
                            const SizedBox(height: 14),
                            GoogleContinueButton(controller: widget.controller),
                          ],
                          const SizedBox(height: 18),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Text('Chưa có tài khoản?'),
                              TextButton(
                                onPressed: busy ? null : _register,
                                child: const Text('Tạo tài khoản'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthBanner extends StatelessWidget {
  const _AuthBanner({required this.message, required this.isError});
  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final bg = isError ? AppColors.errorSoft : AppColors.sand;
    final fg = isError ? AppColors.error : AppColors.primaryDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
            size: 18,
            color: fg,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: fg,
                fontSize: 13,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
