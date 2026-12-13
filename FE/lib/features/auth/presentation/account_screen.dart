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
    final profile = state.activeProfile;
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
                SurfaceCard(
                  key: const Key('account-identity'),
                  borderColor: AppColors.outlineStrong,
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (signedIn)
                              AvatarInitials(
                                label: account.email,
                                size: 44,
                                background: AppColors.sand,
                                foreground: AppColors.primaryDark,
                              )
                            else
                              const IconBadge(
                                icon: Icons.explore_outlined,
                                iconSize: 22,
                              ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (signedIn) ...[
                                    SelectableText(
                                      account.email,
                                      key: const Key('account-email'),
                                      style: text.titleMedium,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Đã đồng bộ tài khoản',
                                      style: text.bodySmall?.copyWith(
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                  ] else ...[
                                    Text(
                                      'Bạn đang xem thử',
                                      style: text.titleMedium,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Đăng nhập để lưu chuyến đi và chi tiêu của bạn.',
                                      style: text.bodySmall,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (signedIn) ...[
                        const Divider(height: 1),
                        GroupedActionRow(
                          key: const Key('account-security-button'),
                          icon: Icons.shield_outlined,
                          iconBackground: AppColors.sand,
                          iconColor: AppColors.primaryDark,
                          title: 'Bảo mật và dữ liệu',
                          subtitle: account.activeSessionCount > 0
                              ? '${account.activeSessionCount} phiên đăng nhập · Quyền riêng tư'
                              : 'Thiết bị đăng nhập và quyền riêng tư',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  SecurityScreen(controller: controller!),
                            ),
                          ),
                        ),
                      ],
                      if (controller != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: signedIn
                              ? OutlinedButton.icon(
                                  key: const Key('account-logout-button'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.error,
                                    side: const BorderSide(
                                      color: AppColors.error,
                                    ),
                                  ),
                                  onPressed: controller!.busy
                                      ? null
                                      : controller!.logout,
                                  icon: const Icon(
                                    Icons.logout_rounded,
                                    size: 19,
                                  ),
                                  label: const Text('Đăng xuất'),
                                )
                              : FilledButton(
                                  key: const Key('account-logout-button'),
                                  onPressed: controller!.busy
                                      ? null
                                      : controller!.leaveDemo,
                                  child: const Text('Đăng nhập'),
                                ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const SectionHeader(title: 'Sở thích du lịch'),
                const SizedBox(height: 8),
                SurfaceCard(
                  padding: EdgeInsets.zero,
                  child: GroupedActionRow(
                    key: const Key('travel-preferences-button'),
                    icon: Icons.tune_rounded,
                    iconBackground: AppColors.sand,
                    iconColor: AppColors.primaryDark,
                    title: profile?.displayName.trim().isNotEmpty == true
                        ? profile!.displayName
                        : 'Hồ sơ du lịch',
                    subtitle: profile == null
                        ? 'Chọn nhịp đi, thể lực và sở thích'
                        : 'Nhịp đi ${travelPaceLabel(profile.pace).toLowerCase()} · Sở thích và thể lực',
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
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
