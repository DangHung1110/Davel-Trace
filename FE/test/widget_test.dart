import 'package:davel_trace/app.dart';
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

  testWidgets('the planner shortcut returns to the selected tab', (
    tester,
  ) async {
    await tester.pumpWidget(
      DavelTraceApp(repository: FakeManagementRepository(seeded: true)),
    );
    await tester.pumpAndSettle();

    await tapKey(tester, 'expenses-tab');
    await tapKey(tester, 'planner-tab');
    expect(find.text('Lập lịch chuyến đi'), findsOneWidget);
    expect(find.byKey(const Key('source-status-banner')), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      3,
    );
  });

  testWidgets('opens account before preferences and creates a travel profile', (
    tester,
  ) async {
    final repository = FakeManagementRepository();
    await tester.pumpWidget(DavelTraceApp(repository: repository));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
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
}
