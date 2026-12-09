import 'package:flutter/material.dart';

import '../../../app_state.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../profile/profile.dart';
import '../application/auth_controller.dart';
import 'security_screen.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key, required this.state, this.controller});
  final AppState state;
  final AuthController? controller;

  @override
  Widget build(BuildContext context) {
    final account = controller?.account;
    final signedIn =
        controller?.status == AuthStatus.authenticated && account != null;
    final profileName = state.activeProfile?.displayName.trim() ?? '';
    final displayTitle = signedIn
        ? (profileName.isNotEmpty ? profileName : 'Tài khoản của bạn')
        : 'Bạn đang xem thử';
    final text = Theme.of(context).textTheme;
    return ColoredBox(
      color: AppColors.canvas,
      child: Column(
        children: [
          const AppHeader(section: 'Tài khoản', compact: true),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                if (signedIn)
                  HeroBannerCard(
                    padding: const EdgeInsets.all(18),
                    radius: 20,
                    child: Row(
                      key: const Key('account-identity'),
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        AvatarInitials(
                          label: profileName.isNotEmpty
                              ? profileName
                              : account.email,
                          size: 52,
                          background: Colors.white.withValues(alpha: 0.2),
                          foreground: Colors.white,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                displayTitle,
                                style: text.titleLarge?.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 3),
                              SelectableText(
                                account.email,
                                key: const Key('account-email'),
                                style: text.bodySmall?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.88),
                                ),
                              ),
                              const SizedBox(height: 8),
                              StatusPill(
                                icon: Icons.verified_user_rounded,
                                label: 'Đã đồng bộ tài khoản',
                                background: Colors.white.withValues(
                                  alpha: 0.16,
                                ),
                                foreground: Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  SurfaceCard(
                    key: const Key('account-identity'),
                    elevated: true,
                    radius: 20,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const IconBadge(
                              icon: Icons.explore_rounded,
                              background: AppColors.sand,
                              foreground: AppColors.primary,
                              size: 46,
                              iconSize: 24,
                              radius: 14,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(displayTitle, style: text.titleMedium),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Đăng nhập để lưu chuyến đi và chi tiêu của bạn.',
                                    style: text.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (controller != null) ...[
                          const SizedBox(height: 16),
                          FilledButton(
                            key: const Key('account-logout-button'),
                            onPressed: controller!.busy
                                ? null
                                : controller!.leaveDemo,
                            child: const Text('Đăng nhập'),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 20),
                const SectionHeader(title: 'Cài đặt và trải nghiệm'),
                const SizedBox(height: 10),
                GroupedSettingsCard(
                  children: [
                    if (signedIn)
                      GroupedActionRow(
                        key: const Key('account-security-button'),
                        icon: Icons.shield_outlined,
                        iconBackground: AppColors.sand,
                        iconColor: AppColors.primary,
                        title: 'Bảo mật và dữ liệu',
                        subtitle: 'Thiết bị đăng nhập và quyền riêng tư',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                SecurityScreen(controller: controller!),
                          ),
                        ),
                      ),
                    GroupedActionRow(
                      key: const Key('travel-preferences-button'),
                      icon: Icons.tune_rounded,
                      iconBackground: AppColors.tertiarySoft,
                      iconColor: AppColors.tertiary,
                      title: 'Sở thích du lịch',
                      subtitle: 'Nhịp đi, thể lực và sở thích của bạn',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(
                              title: const Text('Sở thích du lịch'),
                            ),
                            body: AnimatedBuilder(
                              animation: state,
                              builder: (_, _) => ProfileScreen(
                                state: state,
                                showHeader: false,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (signedIn && controller != null) ...[
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('account-logout-button'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: const BorderSide(color: Color(0xFFFECDD3)),
                        backgroundColor: AppColors.surface,
                      ),
                      onPressed: controller!.busy ? null : controller!.logout,
                      icon: const Icon(Icons.logout_rounded, size: 19),
                      label: const Text('Đăng xuất'),
                    ),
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
