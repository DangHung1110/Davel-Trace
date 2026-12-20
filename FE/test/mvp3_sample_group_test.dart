import 'package:davel_trace/core/networking/api_client.dart';
import 'package:davel_trace/features/groups/data/sample_group.dart';
import 'package:davel_trace/features/groups/groups.dart';
import 'package:davel_trace/shared/widgets/mvp3_components.dart';
import 'package:davel_trace/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

void main() {
  test(
    'Group covers and expenses stay with the selected sample trip',
    () async {
      final sample = SampleGroupClient();
      addTearDown(sample.close);
      final repo = GroupRepository(
        ApiClient(client: sample, baseUrl: 'https://sample.invalid'),
      );
      expect((await repo.list()).map((e) => e['trip_id']), [
        'sample',
        'coast',
        'food',
      ]);
      await repo.setCover('food', null, preset: 'son-tra');
      expect((await repo.list()).last['cover_id'], 'son-tra');
      await repo.setCover('sample', 'aGVsbG8=');
      expect(await repo.cover('sample'), 'aGVsbG8=');
      expect(await repo.cover('coast'), isNull);
      await repo.setCover('sample', null);
      expect(await repo.cover('sample'), isNull);
      expect((await repo.get('food'))['cover_id'], 'son-tra');
      final before = await repo.get('coast');
      await repo.createExpense('sample', {
        'kind': 'expense',
        'payer_id': 'an',
        'member_ids': ['an', 'mi'],
        'amount_vnd': 4321,
      }, 'separate');
      expect((await repo.get('coast'))['spent_vnd'], before['spent_vnd']);
      expect(
        (await repo.get('sample'))['spent_vnd'],
        isNot(before['spent_vnd']),
      );
    },
  );

  test(
    'Demo ledger recomputes exact shares, corrections and session isolation',
    () async {
      final sample = SampleGroupClient();
      addTearDown(sample.close);
      final repo = GroupRepository(
        ApiClient(client: sample, baseUrl: 'https://sample.invalid'),
      );
      const trip = 'sample';
      final expense = {
        'kind': 'expense',
        'payer_id': 'an',
        'member_ids': ['mi', 'an', 'dat'],
        'amount_vnd': 100001,
      };
      final after = await repo.createExpense(trip, expense, 'expense-1');
      expect(after['balance'], {
        'an': 6667,
        'dat': -33334,
        'mi': -33333,
        'vy': 60000,
      });
      final repeated = await repo.createExpense(trip, expense, 'expense-1');
      expect(repeated['spent_vnd'], 870001);
      final id = (after['expenses'] as List).first['id'];
      final edited = await repo.patch(trip, '/expenses/$id', {
        'amount_vnd': 150000,
      });
      expect(edited['balance']['an'], 40000);
      final undo = await repo.delete(trip, '/expenses/$id');
      expect(undo['spent_vnd'], 770000);
      final fund = await repo.createFundContribution(trip, {
        'member_id': 'an',
        'amount_vnd': 200000,
      }, 'dep');
      expect(fund['fund']['balance_vnd'], 1550000);
      final paid = await repo.createExpense(trip, {
        ...expense,
        'source': 'fund',
      }, 'food');
      expect(paid['fund']['balance_vnd'], 1449999);
      expect(paid['balance']['an'], -60000);
      final fresh = SampleGroupClient();
      addTearDown(fresh.close);
      final initial = await GroupRepository(
        ApiClient(client: fresh, baseUrl: 'https://sample.invalid'),
      ).get(trip);
      expect(initial['fund']['balance_vnd'], 1350000);
    },
  );

  setUpAll(() async {
    final font = FontLoader('Be Vietnam Pro')
      ..addFont(rootBundle.load('assets/fonts/BeVietnamPro-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/BeVietnamPro-SemiBold.ttf'));
    await font.load();
  });
  for (final dark in [false, true]) {
    testWidgets('Interactive sample group covers all tabs (dark=$dark)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = dark
          ? const Size(320, 720)
          : const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final sample = SampleGroupClient();
      addTearDown(sample.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          home: GroupTripScreen(
            repository: GroupRepository(
              ApiClient(client: sample, baseUrl: 'https://sample.invalid'),
            ),
            tripId: 'sample',
            onOpenPlanning: () async =>
                fail('The sample must not issue planning requests'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Chuyến đi mẫu · Tải lại trang để đặt lại'),
        findsOneWidget,
      );
      expect(find.byType(Mvp3VoteOptionTile), findsNWidgets(3));
      Future<void> tap(String id) async {
        final f = find.byKey(Key(id));
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap('group-option-relaxed');
      expect(
        tester
            .widget<Mvp3VoteOptionTile>(
              find.byKey(const Key('group-option-relaxed')),
            )
            .votes,
        2,
      );
      for (final entry in {
        'plans': 'Lịch của nhóm',
        'suggestions': 'Cầu Rồng',
        'chat': 'Mình tới trong 12 phút nữa.',
        'members': 'Thảo Vy',
        'expenses': 'Số dư quỹ chung',
      }.entries) {
        final target = find.byKey(Key('open-group-${entry.key}'));
        await tester.scrollUntilVisible(
          target,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(find.text(entry.value), findsOneWidget);
        if (entry.key == 'expenses') {
          await tap('add-group-contribution');
          await tester.enterText(
            find.byKey(const Key('group-contribution-amount')),
            '250000',
          );
          await tap('save-group-contribution');
          expect(find.textContaining('1.600.000'), findsWidgets);
          await tap('add-group-expense');
          await tester.enterText(
            find.byKey(const Key('group-expense-name')),
            'Bánh tráng',
          );
          await tester.enterText(
            find.byKey(const Key('group-expense-amount')),
            '90001',
          );
          await tap('split-dat');
          expect(find.textContaining('30.001'), findsOneWidget);
          await tap('save-group-expense');
          expect(find.byKey(const Key('group-expense-name')), findsNothing);
        }
        if (entry.key == 'chat') {
          await tester.enterText(
            find.byKey(const Key('group-chat-draft')),
            'Hẹn cả nhóm lúc 9 giờ',
          );
          await tap('send-group-message');
          expect(find.text('Hẹn cả nhóm lúc 9 giờ'), findsOneWidget);
        }
        if (entry.key == 'suggestions') {
          await tap('add-group-suggestion');
          await tester.tap(find.text('Tìm địa điểm'));
          await tester.pumpAndSettle();
          await tap('group-place-demo-son-tra');
          await tap('submit-group-suggestion');
          expect(find.text('Bán đảo Sơn Trà'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
