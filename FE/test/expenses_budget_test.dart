import 'package:davel_trace/app_state.dart';
import 'package:davel_trace/features/expenses/expenses.dart';
import 'package:davel_trace/features/management/data/demo_management_repository.dart';
import 'package:davel_trace/features/management/domain/models.dart';
import 'package:davel_trace/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('budget breakdown and dated ledger fit at 200% text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 690);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final repository = DemoManagementRepository();
    repository.expenses.addAll([
      ExpenseItem(
        id: 'food',
        label: 'Bữa trưa',
        amountVnd: 85000,
        category: 'food',
        spentAt: DateTime(2026, 12, 13),
        notes: '',
        version: 1,
      ),
      ExpenseItem(
        id: 'transport',
        label: 'Xe về khách sạn',
        amountVnd: 45000,
        category: 'transport',
        spentAt: DateTime(2026, 12, 13),
        notes: '',
        version: 1,
      ),
    ]);
    final state = AppState(repository)
      ..activeTrip = repository.trips.single
      ..expenses = repository.expenses
      ..expenseSummary = repository.summary;
    addTearDown(state.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: ExpensesScreen(state: state, onOpenTrips: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in [
      'Ăn uống 85.000 ₫',
      'Di chuyển 45.000 ₫',
      '13/12/2026 · 130.000 ₫',
    ]) {
      final item = find.text(label, findRichText: true);
      await tester.scrollUntilVisible(
        item,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(item, findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
