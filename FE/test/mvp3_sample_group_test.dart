import 'package:davel_trace/core/networking/api_client.dart';
import 'package:davel_trace/features/groups/data/sample_group.dart';
import 'package:davel_trace/features/groups/groups.dart';
import 'package:davel_trace/shared/widgets/mvp3_components.dart';
import 'package:davel_trace/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Be Vietnam Pro')
      ..addFont(rootBundle.load('assets/fonts/BeVietnamPro-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/BeVietnamPro-SemiBold.ttf'));
    await font.load();
  });
  for (final dark in [false, true]) {
    testWidgets('Read-only sample group covers all tabs (dark=$dark)', (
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
      expect(find.text('Chuyến đi mẫu · Chỉ xem'), findsOneWidget);
      expect(find.byType(Mvp3VoteOptionTile), findsNWidgets(3));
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
        expect(find.byKey(const Key('add-group-expense')), findsNothing);
        expect(find.byKey(const Key('group-chat-draft')), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
