import 'dart:async';

import 'package:flutter/material.dart';

import '../../../shared/widgets/field_cover.dart';
import '../../../shared/widgets/mvp3_components.dart';
import '../../../shared/widgets/surface_card.dart';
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

  @override
  Widget build(BuildContext context) {
    final m2 = context.mvp2Map;
    final t = context.mvp3;
    final text = Theme.of(context).textTheme;
    final formColumn = ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        const FieldCover(
          compact: true,
          title: 'Davel Trace',
          description: 'Lập lịch và khám phá Đà Nẵng.',
        ),
        const SizedBox(height: 18),
        SurfaceCard(
          elevated: true,
          radius: Mvp3Radii.panel,
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
                  child: AutofillGroup(
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: email,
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
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: widget.controller.busy ? null : _login,
                            child: Text(
                              widget.controller.busy
                                  ? 'Đang xử lý…'
                                  : 'Đăng nhập',
                            ),
                          ),
                          if (widget.controller.googlePlatformAvailable) ...[
                            const SizedBox(height: 10),
                            GoogleContinueButton(controller: widget.controller),
                          ],
                          const SizedBox(height: 6),
                          OverflowBar(
                            alignment: MainAxisAlignment.spaceBetween,
                            overflowAlignment: OverflowBarAlignment.start,
                            children: [
                              TextButton(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => RegisterScreen(
                                      controller: widget.controller,
                                    ),
                                  ),
                                ),
                                child: const Text('Tạo tài khoản'),
                              ),
                              TextButton(
                                onPressed: _openRecovery,
                                child: const Text('Quên mật khẩu?'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SurfaceCard(
                  color: t.paper,
                  borderColor: t.line,
                  radius: Mvp3Radii.md,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  onTap: widget.controller.continueDemo,
                  child: Row(
                    children: [
                      IconBadge(
                        icon: Icons.explore_outlined,
                        background: t.soft,
                        foreground: t.accent,
                        size: 40,
                        iconSize: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Xem thử chuyến đi mẫu',
                              style: text.titleSmall?.copyWith(color: t.accent),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Thay đổi khi xem thử chỉ lưu trên thiết bị này.',
                              style: text.bodySmall?.copyWith(color: t.muted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: t.muted,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ],
            );

    return Scaffold(
      backgroundColor: m2.bg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (!Mvp3Breakpoints.isDesktop(constraints.maxWidth)) {
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: formColumn,
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.all(Mvp3Spacing.desktopPadding),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 440,
                        child: SurfaceCard(
                          elevated: true,
                          radius: Mvp3Radii.panel,
                          padding: EdgeInsets.zero,
                          child: formColumn,
                        ),
                      ),
                      const SizedBox(width: Mvp3Spacing.desktopGap),
                      Expanded(
                        child: SurfaceCard(
                          elevated: true,
                          radius: Mvp3Radii.panel,
                          padding: const EdgeInsets.all(24),
                          child: ListView(
                            children: const [
                              Mvp3TripCoverCard(
                                title: 'Đà Nẵng',
                                subtitle: 'Lịch trình mẫu · 3 ngày 2 đêm',
                                height: 180,
                              ),
                              SizedBox(height: 12),
                              Mvp3SectionHeading(
                                title: 'Gợi ý trong ngày',
                                trailingText: '5 điểm dừng',
                              ),
                              Mvp3StopRow(
                                index: 1,
                                timeText: '07:30',
                                title: 'Chợ Hàn',
                                subtitle: 'Ăn sáng · 40 phút',
                                active: true,
                              ),
                              Mvp3StopRow(
                                index: 2,
                                timeText: '08:20',
                                title: 'Nhà thờ Chính tòa',
                                subtitle: 'Tham quan · 25 phút',
                              ),
                              Mvp3StopRow(
                                index: 3,
                                timeText: '09:00',
                                title: 'Bảo tàng Chăm',
                                subtitle: 'Tham quan · 1 giờ',
                              ),
                              Mvp3StopRow(
                                index: 4,
                                timeText: '10:15',
                                title: 'Cầu Rồng',
                                subtitle: 'Chụp ảnh · 15 phút',
                              ),
                              Mvp3StopRow(
                                index: 5,
                                timeText: '10:45',
                                title: 'Biển Mỹ Khê',
                                subtitle: 'Tắm biển · 1 giờ',
                                showConnector: false,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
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
