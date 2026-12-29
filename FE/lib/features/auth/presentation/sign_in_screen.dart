import 'dart:async';

import 'package:flutter/material.dart';

import '../application/auth_controller.dart';
import 'auth_page.dart';
import 'google_continue_button.dart';
import 'recovery_screen.dart';
import 'register_screen.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.controller});
  final AuthController controller;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen>
    with SingleTickerProviderStateMixin {
  final email = TextEditingController();
  final password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool obscure = true;
  late bool _showForm =
      widget.controller.message != null ||
      widget.controller.errorMessage != null;
  late final AnimationController _sheetController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
    reverseDuration: const Duration(milliseconds: 280),
    value: _showForm ? 1.0 : 0.0,
  );

  void _openForm() {
    widget.controller.clearMessages();
    if (!widget.controller.googleAvailable) {
      unawaited(widget.controller.refreshCapabilities());
    }
    setState(() => _showForm = true);
    if (MediaQuery.disableAnimationsOf(context)) {
      _sheetController.value = 1.0;
    } else {
      unawaited(_sheetController.forward());
    }
  }

  void _openRecovery() {
    widget.controller.clearMessages();
    Navigator.of(context).push(
      authSlideUpRoute<void>(
        (_) => RecoveryScreen(controller: widget.controller),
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
    _sheetController.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void _back() {
    if (widget.controller.busy) return;
    FocusScope.of(context).unfocus();
    password.clear();
    widget.controller.clearMessages();
    setState(() {
      obscure = true;
      _showForm = false;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _sheetController.value = 0.0;
    } else {
      unawaited(_sheetController.reverse());
    }
  }

  void _register() {
    widget.controller.clearMessages();
    Navigator.of(context).push(
      authSlideUpRoute<void>(
        (_) => RegisterScreen(
          controller: widget.controller,
          onOpenSignIn: () {
            Navigator.of(context).pop();
            if (mounted && !_showForm) _openForm();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = authBackground(context);
    return AnimatedBuilder(
      animation: Listenable.merge([widget.controller, _sheetController]),
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_sheetController.value);
        final sheetVisible = _showForm || _sheetController.value > 0.001;
        return PopScope(
          canPop: !_showForm,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _showForm) _back();
          },
          child: ColoredBox(
            color: bg,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Offstage(
                  offstage: _showForm && _sheetController.value >= 0.999,
                  child: IgnorePointer(
                    ignoring: _showForm,
                    child: ExcludeSemantics(
                      excluding: _showForm,
                      child: Transform.scale(
                        scale: 1.0 - (0.04 * t),
                        child: Opacity(
                          opacity: (1.0 - (0.28 * t)).clamp(0.0, 1.0),
                          child: Scaffold(
                            backgroundColor: bg,
                            body: SafeArea(
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 480,
                                  ),
                                  child: LayoutBuilder(
                                    builder: (context, size) {
                                      return SingleChildScrollView(
                                        keyboardDismissBehavior:
                                            ScrollViewKeyboardDismissBehavior
                                                .onDrag,
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            minHeight: size.maxHeight,
                                          ),
                                          child: _welcome(size),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (sheetVisible)
                  FractionalTranslation(
                    translation: Offset(0, 1.0 - t),
                    child: Opacity(
                      opacity: (0.72 + 0.28 * t).clamp(0.0, 1.0),
                      child: _credentials(context),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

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
                authWordmark(40),
                const SizedBox(height: 8),
                const Text(
                  'Lên lịch khám phá Đà Nẵng',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xffd8f3e8), fontSize: 15),
                ),
                const SizedBox(height: 32),
                Image.asset(
                  authArt,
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
                  foregroundColor: authSea,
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
                onPressed: _openForm,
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
    return AuthPage(
      title: 'Chào bạn trở lại',
      subtitle: 'Đăng nhập để mở lịch trình của bạn.',
      back: _back,
      busy: busy,
      children: [
        AutofillGroup(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: email,
                  autocorrect: false,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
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
                const SizedBox(height: 12),
                TextFormField(
                  controller: password,
                  obscureText: obscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _login(),
                  validator: (value) {
                    final raw = value ?? '';
                    if (raw.isEmpty) return 'Nhập mật khẩu của bạn.';
                    if (raw != raw.trim()) {
                      return 'Mật khẩu đang có khoảng trắng thừa ở đầu hoặc cuối.';
                    }
                    return null;
                  },
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      tooltip: obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                      onPressed: () => setState(() => obscure = !obscure),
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
                  AuthAlertBanner(
                    message: widget.controller.errorMessage!,
                    isError: true,
                    onDismiss: widget.controller.clearMessages,
                  ),
                ],
                if (widget.controller.message != null) ...[
                  const SizedBox(height: 12),
                  AuthAlertBanner(
                    message: widget.controller.message!,
                    isError: false,
                    onDismiss: widget.controller.clearMessages,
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
      ],
    );
  }
}
