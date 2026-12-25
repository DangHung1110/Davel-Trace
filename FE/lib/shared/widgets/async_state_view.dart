import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'mvp3_components.dart';

class AsyncStateView extends StatelessWidget {
  const AsyncStateView({
    super.key,
    required this.loading,
    required this.child,
    this.error,
    this.onRetry,
  });

  final bool loading;
  final String? error;
  final VoidCallback? onRetry;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    if (loading) {
      return Scaffold(
        backgroundColor: t.paper,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: const Mvp3StateNotice(
              icon: Icons.refresh_rounded,
              message: 'Đang tải chuyến đi',
              isLoading: true,
            ),
          ),
        ),
      );
    }
    if (error == null) return child;
    return Scaffold(
      backgroundColor: t.paper,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Mvp3StateNotice(
                  icon: Icons.error_outline_rounded,
                  message: 'Chưa tải được chuyến đi',
                  detail: error,
                  isError: true,
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 16),
                  Mvp3ActionButton(
                    key: const Key('retry-api-button'),
                    label: 'Thử lại',
                    icon: Icons.refresh_rounded,
                    onPressed: onRetry,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
