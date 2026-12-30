import 'package:davel_trace/core/auth/auth_session_store.dart';
import 'package:davel_trace/features/auth/application/auth_controller.dart';
import 'package:davel_trace/features/auth/presentation/auth_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_controller_test.dart';

void main() {
  testWidgets(
    'Password recovery supports changing email and returning to login',
    (tester) async {
      final controller = AuthController(
        repository: FakeAuthRepository(),
        sessionStore: MemoryAuthSessionStore(),
      );
      await controller.initialize();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: AuthGate(controller: controller, child: const Text('Trips')),
        ),
      );
      Future<void> press(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await press('Đăng nhập');
      await press('Quên mật khẩu?');
      await tester.enterText(find.byType(TextField), 'demo@example.com');
      await press('Gửi mã');
      await press('Dùng email khác');
      await tester.enterText(find.byType(TextField), 'other@example.com');
      await press('Gửi mã');
      expect(find.text('other@example.com'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'dev-token');
      await tester.enterText(find.byType(TextField).last, 'TravelDemo123');
      await press('Đổi mật khẩu');
      expect(
        find.text('Đổi mật khẩu thành công. Hãy đăng nhập lại.'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'Compact sign in clears password on back and accepts credentials',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = AuthController(
        repository: FakeAuthRepository(),
        sessionStore: MemoryAuthSessionStore(),
      );
      await controller.initialize();
      await tester.pumpWidget(
        MaterialApp(
          home: AuthGate(controller: controller, child: const Text('Trips')),
        ),
      );
      Future<void> tapLogin() async {
        final target = find.text('Đăng nhập');
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      expect(find.text('Davel Trace'), findsOneWidget);
      await tapLogin();
      await tapLogin();
      expect(find.text('Nhập email của bạn.'), findsOneWidget);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'demo@example.com');
      await tester.enterText(fields.last, 'TravelDemo123');
      await tester.tap(find.byTooltip('Hiện mật khẩu'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Ẩn mật khẩu'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapLogin();
      expect(
        tester.widget<TextFormField>(fields.last).controller!.text,
        isEmpty,
      );
      expect(find.byTooltip('Hiện mật khẩu'), findsOneWidget);
      await tester.enterText(fields.last, 'TravelDemo123');
      await tapLogin();
      expect(find.text('Trips'), findsOneWidget);
    },
  );

  testWidgets(
    'Google requires explicit terms and completes through the auth gate',
    (tester) async {
      final repository = FakeAuthRepository();
      var googleCalls = 0;
      final controller = AuthController(
        repository: repository,
        sessionStore: MemoryAuthSessionStore(),
        googleSignIn: () async {
          googleCalls++;
          return repository.login('demo@example.com', 'TravelDemo123');
        },
      );
      await controller.initialize();
      await tester.pumpWidget(
        MaterialApp(
          home: AuthGate(
            controller: controller,
            child: const Text('Signed in'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đăng nhập'));
      await tester.pumpAndSettle();
      final button = find.widgetWithText(
        OutlinedButton,
        'Tiếp tục bằng Google',
      );
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(googleCalls, 0);
      await tester.tap(find.text('Đồng ý và tiếp tục'));
      await tester.pumpAndSettle();
      expect(googleCalls, 1);
      expect(find.text('Signed in'), findsOneWidget);
    },
  );

  testWidgets('Google on the registration route returns to the app', (
    tester,
  ) async {
    final repository = FakeAuthRepository();
    var googleCalls = 0;
    final controller = AuthController(
      repository: repository,
      sessionStore: MemoryAuthSessionStore(),
      googleSignIn: () async {
        googleCalls++;
        return repository.login('demo@example.com', 'TravelDemo123');
      },
    );
    await controller.initialize();
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(controller: controller, child: const Text('Trips')),
      ),
    );
    final register = find.text('Tạo tài khoản');
    await tester.ensureVisible(register);
    await tester.tap(register);
    await tester.pumpAndSettle();

    final google = find.widgetWithText(OutlinedButton, 'Tiếp tục bằng Google');
    expect(google, findsOneWidget);
    await tester.tap(google);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Quay lại'));
    await tester.tap(find.text('Quay lại'));
    await tester.pumpAndSettle();
    expect(googleCalls, 0);

    await tester.tap(google);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đồng ý và tiếp tục'));
    await tester.pumpAndSettle();
    expect(googleCalls, 1);
    expect(find.text('Trips'), findsOneWidget);
    expect(find.text('Tạo tài khoản bằng email'), findsNothing);
  });

  testWidgets('mobile auth screen fits and labels demo honestly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = AuthController(
      repository: FakeAuthRepository(),
      sessionStore: MemoryAuthSessionStore(),
    );
    await controller.initialize();
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(controller: controller, child: const Text('Demo shell')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Davel Trace'), findsOneWidget);
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(find.text('Tạo tài khoản'), findsOneWidget);
    expect(find.text('Xem thử chuyến đi mẫu'), findsNothing);
    expect(tester.takeException(), isNull);

    controller.continueDemo();
    await tester.pump();
    expect(find.text('Demo shell'), findsOneWidget);
  });

  testWidgets('registration checks confirmation and opens email verification', (
    tester,
  ) async {
    final repository = FakeAuthRepository();
    final controller = AuthController(
      repository: repository,
      sessionStore: MemoryAuthSessionStore(),
    );
    await controller.initialize();
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(controller: controller, child: const Text('Trips')),
      ),
    );
    await tester.tap(find.text('Tạo tài khoản'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'traveler@example.com');
    await tester.enterText(fields.at(1), 'DavelTrace123');
    await tester.enterText(fields.at(2), 'DavelTrace124');
    final terms = find.byType(CheckboxListTile);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -240));
    await tester.pumpAndSettle();
    await tester.ensureVisible(terms);
    await tester.pumpAndSettle();
    await tester.tap(terms);
    await tester.pumpAndSettle();
    final submit = find.widgetWithText(FilledButton, 'Tạo tài khoản');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Hai mật khẩu chưa khớp.'), findsOneWidget);
    expect(repository.registeredEmail, isNull);

    await tester.ensureVisible(fields.at(2));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(2), 'DavelTrace123');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận email'), findsOneWidget);
    expect(find.text('traveler@example.com'), findsOneWidget);
    expect(repository.registeredEmail, 'traveler@example.com');
    await tester.ensureVisible(find.text('Gửi lại mã xác thực'));
    await tester.tap(find.text('Gửi lại mã xác thực'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'dev-token');
    await tester.ensureVisible(find.text('Xác thực'));
    await tester.tap(find.text('Xác thực'));
    await tester.pumpAndSettle();
    expect(find.text('Chào bạn trở lại'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('primary auth actions remain reachable at 200% text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = AuthController(
      repository: FakeAuthRepository(),
      sessionStore: MemoryAuthSessionStore(),
    );
    await controller.initialize();
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(controller: controller, child: const Text('Demo shell')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(find.text('Tạo tài khoản'), findsOneWidget);
    expect(find.text('Xem thử chuyến đi mẫu'), findsNothing);
    await tester.ensureVisible(find.text('Đăng nhập'));
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Quên mật khẩu?'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(find.text('Quên mật khẩu?'), findsOneWidget);
    await tester.tap(find.text('Quên mật khẩu?'));
    await tester.pumpAndSettle();
    expect(find.text('Khôi phục tài khoản đang chờ xóa'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
