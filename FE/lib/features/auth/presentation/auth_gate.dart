import 'package:flutter/material.dart';

import '../application/auth_controller.dart';
import 'sign_in_screen.dart';
import 'verify_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.controller,
    required this.child,
    this.authenticatedChild,
  });
  final AuthController controller;
  final Widget child;
  final Widget? authenticatedChild;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final page = switch (controller.status) {
        AuthStatus.initializing => const Scaffold(
          key: ValueKey('auth-initializing'),
          body: Center(child: CircularProgressIndicator()),
        ),
        AuthStatus.signedOut => SignInScreen(
          key: const ValueKey('auth-signed-out'),
          controller: controller,
        ),
        AuthStatus.verificationRequired => VerifyScreen(
          key: const ValueKey('auth-verify'),
          controller: controller,
        ),
        AuthStatus.demo => KeyedSubtree(
          key: const ValueKey('auth-demo'),
          child: child,
        ),
        AuthStatus.authenticated => KeyedSubtree(
          key: const ValueKey('auth-authenticated'),
          child: authenticatedChild ?? child,
        ),
      };
      return AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 240),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: page,
      );
    },
  );
}
