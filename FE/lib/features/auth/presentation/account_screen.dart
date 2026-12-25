import 'package:flutter/material.dart';

import '../../../app_state.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/mvp3_components.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../management/management.dart';
import '../../profile/profile.dart';
import '../application/auth_controller.dart';
import 'security_screen.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key, required this.state, this.controller});
  final AppState state;
  final AuthController? controller;

  @override
  Widget build(BuildContext context) {
    final ctrl = controller;
    if (ctrl == null) return _buildBody(context);
    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final t = context.mvp3;
    final themeCtrl = ThemeControllerScope.maybeOf(context);
    final account = controller?.account;
    final signedIn =
        controller?.status == AuthStatus.authenticated && account != null;
    final profileName = state.activeProfile?.displayName.trim() ?? '';
    final displayTitle = signedIn
        ? (profileName.isNotEmpty ? profileName : 'Tài khoản của bạn')
        : 'Bạn đang xem thử';
    final text = Theme.of(context).textTheme;

    return ColoredBox(
      color: t.paper,
      child: Column(
        children: [
          const AppHeader(
            section: 'Hồ sơ',
            compact: true,
            showThemeToggle: true,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              children: [
                if (signedIn)
                  Column(
                    key: const Key('account-identity'),
                    children: [
                      AvatarInitials(
                        label: profileName.isNotEmpty
                            ? profileName
                            : account.email,
                        size: 85,
                        background: t.soft,
                        foreground: t.accent,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        displayTitle,
                        textAlign: TextAlign.center,
                        style: text.headlineSmall?.copyWith(color: t.ink),
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        account.email,
                        key: const Key('account-email'),
                        textAlign: TextAlign.center,
                        style: text.bodySmall?.copyWith(color: t.muted),
                      ),
                      const SizedBox(height: 10),
                      StatusPill(
                        icon: Icons.verified_user_rounded,
                        label: 'Đã đồng bộ tài khoản',
                        background: t.soft,
                        foreground: t.accent,
                      ),
                    ],
                  )
                else
                  SurfaceCard(
                    key: const Key('account-identity'),
                    color: t.ground,
                    borderColor: Colors.transparent,
                    radius: Mvp3Radii.lg,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            IconBadge(
                              icon: Icons.explore_rounded,
                              background: t.soft,
                              foreground: t.accent,
                              size: 48,
                              iconSize: 24,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayTitle,
                                    style: text.titleMedium?.copyWith(
                                      color: t.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Đăng nhập để lưu chuyến đi và chi tiêu của bạn.',
                                    style: text.bodySmall?.copyWith(
                                      color: t.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (controller != null) ...[
                          const SizedBox(height: 16),
                          Mvp3ActionButton(
                            key: const Key('account-logout-button'),
                            label: 'Đăng nhập',
                            icon: Icons.arrow_forward_rounded,
                            onPressed: controller!.busy
                                ? null
                                : controller!.leaveDemo,
                          ),
                        ],
                      ],
                    ),
                  ),
                const Mvp3SectionHeading(title: 'Cài đặt tài khoản'),
                if (themeCtrl != null)
                  Mvp3ListRow(
                    key: const Key('account-theme-row'),
                    icon: t.isDark
                        ? Icons.dark_mode_rounded
                        : Icons.light_mode_rounded,
                    title: 'Giao diện',
                    subtitle: t.isDark ? 'Xanh vịnh (Tối)' : 'Cát sáng (Sáng)',
                    toneIndex: 2,
                    trailing: Switch(
                      key: const Key('account-theme-switch'),
                      value: t.isDark,
                      activeThumbColor: t.accent,
                      onChanged: (dark) => themeCtrl.setMode(
                        dark ? ThemeMode.dark : ThemeMode.light,
                      ),
                    ),
                    onTap: themeCtrl.toggle,
                  ),
                if (signedIn)
                  Mvp3ListRow(
                    key: const Key('account-security-button'),
                    icon: Icons.shield_outlined,
                    title: 'Bảo mật và dữ liệu',
                    subtitle: 'Thiết bị đăng nhập và quyền riêng tư',
                    toneIndex: 0,
                    onTap: () {
                      controller!.clearMessages();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              SecurityScreen(controller: controller!),
                        ),
                      );
                    },
                  ),
                if (state.repository is DemoManagementRepository || signedIn)
                  Mvp3ListRow(
                    key: const Key('open-travel-welcome'),
                    icon: Icons.interests_outlined,
                    title: state.profiles.isEmpty
                        ? 'Tạo hồ sơ du lịch'
                        : 'Chọn sở thích bằng ảnh',
                    subtitle: 'Hoạt động, nhịp đi và mức chi tiêu',
                    toneIndex: 3,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (page) => TravelWelcome(
                          state: state,
                          onDone: () => Navigator.pop(page),
                        ),
                      ),
                    ),
                  ),
                Mvp3ListRow(
                  key: const Key('travel-preferences-button'),
                  icon: Icons.tune_rounded,
                  title: 'Sở thích du lịch',
                  subtitle: 'Nhịp đi, thể lực và sở thích của bạn',
                  toneIndex: 1,
                  showDivider: signedIn && controller != null,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Sở thích du lịch')),
                        body: AnimatedBuilder(
                          animation: state,
                          builder: (_, _) =>
                              ProfileScreen(state: state, showHeader: false),
                        ),
                      ),
                    ),
                  ),
                ),
                if (signedIn && controller != null) ...[
                  const SizedBox(height: 18),
                  Mvp3ActionButton(
                    key: const Key('account-logout-button'),
                    label: 'Đăng xuất',
                    icon: Icons.logout_rounded,
                    outline: true,
                    error: true,
                    onPressed: controller!.busy ? null : controller!.logout,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
