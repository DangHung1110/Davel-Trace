import 'package:davel_trace/app.dart';
import 'package:davel_trace/features/planning/presentation/plan_metadata.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_management_repository.dart';

Future<void> tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('opens account before preferences and creates a travel profile', (
    tester,
  ) async {
    final repository = FakeManagementRepository();
    await tester.pumpWidget(DavelTraceApp(repository: repository));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('phone-bottom-bar')), findsOneWidget);
    await tapKey(tester, 'profile-tab');
    await tapKey(tester, 'travel-preferences-button');
    final profileName = find.byKey(const Key('profile-name-field'));
    await tester.scrollUntilVisible(
      profileName,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(profileName, 'Hùng');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tapKey(tester, 'profile-more-options');
    final fitness = find.byKey(const Key('profile-fitness-slider'));
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      fitness.hitTestable(),
      120,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getRect(fitness).centerRight - const Offset(24, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(fitness).value, 3);

    final save = find.byKey(const Key('create-first-profile-button'));
    await tester.scrollUntilVisible(
      save.hitTestable(),
      120,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(save.hitTestable());
    await tester.pumpAndSettle();

    expect(repository.profiles.single.displayName, 'Hùng');
    expect(repository.profiles.single.fitness, 3);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tapKey(tester, 'itinerary-tab');
    expect(find.text('Chưa có chuyến đi'), findsOneWidget);
  });

  testWidgets('creates a trip and adds a manual activity', (tester) async {
    final repository = FakeManagementRepository(seeded: true);
    await tester.pumpWidget(DavelTraceApp(repository: repository));
    await tester.pumpAndSettle();

    expect(find.text('Cuối tuần Đà Nẵng'), findsOneWidget);
    await tapKey(tester, 'open-trip-trip-1');
    await tapKey(tester, 'itinerary-manual-tab');
    await tapKey(tester, 'add-activity-button');
    await tester.enterText(
      find.byKey(const Key('activity-title-field')),
      'Cầu Rồng',
    );
    await tapKey(tester, 'save-activity-button');

    expect(find.text('Cầu Rồng'), findsOneWidget);
    expect(repository.activities.single.source, 'manual');
  });

  testWidgets('persists an expense and updates the budget summary', (
    tester,
  ) async {
    final repository = FakeManagementRepository(seeded: true);
    await tester.pumpWidget(DavelTraceApp(repository: repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Chi tiêu').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'add-expense-button');
    await tester.enterText(
      find.byKey(const Key('expense-title-field')),
      'Mì Quảng',
    );
    await tester.enterText(
      find.byKey(const Key('expense-amount-field')),
      '50000',
    );
    await tapKey(tester, 'save-expense-button');

    final expenseLabel = find.text('Mì Quảng');
    await tester.scrollUntilVisible(
      expenseLabel,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(expenseLabel, findsOneWidget);
    expect(find.text('50.000 ₫'), findsNWidgets(2));
    expect(repository.expenses.single.amountVnd, 50000);
  });

  testWidgets('deleting a trip closes dialog cleanly without blank screen', (
    tester,
  ) async {
    final repository = FakeManagementRepository(seeded: true);
    await tester.pumpWidget(DavelTraceApp(repository: repository));
    await tester.pumpAndSettle();

    await tapKey(tester, 'open-trip-trip-1');
    expect(find.text('Cuối tuần Đà Nẵng'), findsOneWidget);
    expect(find.byKey(const Key('open-plan-with-ai-button')), findsNothing);

    await tester.tap(find.byTooltip('Tùy chọn chuyến đi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa chuyến đi'));
    await tester.pumpAndSettle();
    expect(find.text('Xóa chuyến đi?'), findsOneWidget);

    await tester.tap(find.text('Xác nhận'));
    await tester.pumpAndSettle();

    expect(find.text('Xóa chuyến đi?'), findsNothing);
    expect(find.text('Chuyến đi của bạn'), findsOneWidget);
    expect(find.text('Chưa có chuyến đi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('friendlyPlanWarning hides internal weather and pool-count dev notes', () {
    expect(
      friendlyPlanWarning(
        'khong lay duoc du bao thoi tiet, dung nhiet do gia dinh 30.0C (mua coi nhu 0%)',
      ),
      isNull,
    );
    expect(
      friendlyPlanWarning('chi tra 1 phuong an dap ung du yeu cau'),
      isNull,
    );
    expect(
      friendlyPlanWarning('chi phi la uoc tinh, co the thay doi thuc te'),
      'Chi phí trong lịch là mức ước tính, có thể thay đổi thực tế.',
    );
  });
}
