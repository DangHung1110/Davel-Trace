import 'dart:convert';

import 'package:davel_trace/core/networking/api_client.dart';
import 'package:davel_trace/features/groups/data/group_repository.dart';
import 'package:davel_trace/features/groups/presentation/group_plans_screen.dart';
import 'package:davel_trace/features/groups/presentation/group_shared.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _optionId = 'island-option';

class _PlansFixture {
  _PlansFixture({this.role = 'member', this.fail = false});

  String role;
  bool active = false;
  final bool fail;
  bool voted = false;
  int accepted = 0;
  Json? resubmitted;

  Json get group => {
    'trip_id': 'trip-1',
    'role': role,
    'suggestions': [
      {'poi_id': 'market', 'title': 'Chợ Hàn'},
    ],
  };

  Json get option => {
    'id': _optionId,
    'rank': 1,
    'profile': 'experience',
    'total_km': 12.5,
    'total_cost_vnd': 800000,
    'vote_count': voted ? 1 : 0,
    'priority_matches': ['museum'],
    'priority_unmatched': ['market'],
    'must_visit_conflicts': [
      {'poi_id': 'market', 'name': 'Chợ Hàn', 'can_override': true},
    ],
    'access_fees': [
      {
        'name': 'Vé Bà Nà',
        'day': 1,
        'vnd': 800000,
        'travelers': 2,
        'estimate': false,
      },
    ],
    'segments': [
      {
        'day': 2,
        'transfers': [
          {
            'name': 'Cáp treo Bà Nà',
            'mode': 'cable_car',
            'minutes': 20,
            'runs': '08:00-16:30',
          },
        ],
      },
    ],
    'warnings': ['Giờ về có thể thay đổi.'],
    'window': {'day': 2, 'date': '2026-12-08', 'start_time': '13:20'},
    'activities': [
      {
        'id': 'stop-1',
        'name': 'Bảo tàng Chăm',
        'poi_id': 'museum',
        'day': 2,
        'date': '2026-12-08',
        'start': '14:00',
        'end': '15:00',
      },
    ],
  };

  Json get plans => {
    'active': active ? option : null,
    'round': active
        ? null
        : {
            'id': 'round-1',
            'my_vote': voted ? _optionId : null,
            'alternatives': [option],
          },
  };

  Future<http.Response> respond(http.Request request) async {
    final path = request.url.path;
    const root = '/v1/trip-groups/trip-1';
    if (path == '$root/plans' && fail) {
      return http.Response('{"detail":"Kết nối gián đoạn."}', 500);
    }
    if (path == '/v1/planning-requests/round-1') {
      return http.Response(
        jsonEncode({
          'trip_id': 'trip-1',
          'request_kind': 'replan',
          'source_version_id': 'active-1',
          'target_count': 3,
          'constraint_overrides': {
            'areas': ['trung_tam'],
            'must_visit': ['market'],
          },
          'remaining_context': {'remaining_from': '2026-12-08T13:20:00+07:00'},
        }),
        200,
      );
    }
    if (path == '/v1/trips/trip-1/replans') {
      expect(request.method, 'POST');
      expect(request.headers['idempotency-key'], isNotEmpty);
      resubmitted = jsonObject(jsonDecode(request.body));
      return http.Response(
        jsonEncode({
          'alternatives': [option],
        }),
        201,
      );
    }
    if (path == '$root/plans/round-1/vote') {
      expect(request.method, 'PUT');
      voted = (jsonDecode(request.body) as Map)['alternative_id'] == _optionId;
    } else if (path == '/v1/itinerary-alternatives/$_optionId/accept') {
      expect(request.method, 'POST');
      accepted++;
      active = true;
    } else if (path != '$root/plans' && path != root) {
      throw StateError('Unexpected request $path');
    }
    return http.Response.bytes(
      utf8.encode(jsonEncode(path == root ? group : plans)),
      200,
    );
  }

  Future<GroupState> mount(
    WidgetTester tester, {
    Future<void> Function()? openPlanning,
    Future<void> Function()? openReplan,
  }) async {
    final repository = GroupRepository(
      ApiClient(baseUrl: 'http://example.test', client: MockClient(respond)),
    );
    final state = GroupState(repository, 'trip-1', group);
    addTearDown(state.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: GroupPlansScreen(
          group: state,
          onOpenPlanning: openPlanning ?? () async {},
          onOpenReplan: openReplan,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return state;
  }
}

Future<void> _show(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    150,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.pumpAndSettle();
  expect(finder, findsOneWidget);
}

void main() {
  testWidgets('members vote in a readable two-day replan detail', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final fixture = _PlansFixture();
    final state = await fixture.mount(tester);
    final option = find.byKey(const Key('open-group-alternative-$_optionId'));
    await _show(tester, option);
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(find.text('Trải nghiệm'), findsOneWidget);
    final vote = find.byKey(
      const Key('vote-group-detail-alternative-$_optionId'),
    );
    final accept = find.byKey(
      const Key('accept-group-detail-alternative-$_optionId'),
    );
    await _show(tester, vote);
    expect(accept, findsNothing);
    expect(find.byKey(const Key('keep-group-place-market')), findsNothing);
    await tester.tap(vote);
    await tester.pumpAndSettle();
    expect(fixture.voted, isTrue);
    expect(find.text('Đã chọn · 1'), findsOneWidget);
    state.update({...fixture.group, 'role': 'leader'});
    await tester.pumpAndSettle();
    expect(accept, findsOneWidget);
    await _show(tester, find.textContaining('Vé Bà Nà · Ngày 2'));
    await _show(tester, find.textContaining('16:30'));
    await _show(tester, find.text('Giờ về có thể thay đổi.'));
    await _show(tester, find.text('Ngày 2 · 8/12/2026'));
    expect(find.textContaining('Ngày 1'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'leader keeps a point while preserving the group replan request',
    (tester) async {
      final fixture = _PlansFixture(role: 'leader');
      await fixture.mount(tester);
      await tester.tap(
        find.byKey(const Key('open-group-alternative-$_optionId')),
      );
      await tester.pumpAndSettle();
      final keep = find.byKey(const Key('keep-group-place-market'));
      await _show(tester, keep);
      await tester.tap(keep.hitTestable());
      await tester.pumpAndSettle();
      expect(fixture.resubmitted, isNull);
      await tester.tap(find.text('Tạo lại phương án'));
      await tester.pumpAndSettle();
      expect(fixture.resubmitted, {
        'target_count': 3,
        'source_version_id': 'active-1',
        'remaining_from': '2026-12-08T13:20:00+07:00',
        'changed_constraints': {
          'areas': ['trung_tam'],
          'must_visit': ['market'],
          'must_visit_override': ['market'],
        },
      });
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('leaders publish in details and have separate active actions', (
    tester,
  ) async {
    var openings = 0;
    var changes = 0;
    final fixture = _PlansFixture(role: 'leader');
    await fixture.mount(
      tester,
      openPlanning: () async => openings++,
      openReplan: () async => changes++,
    );
    await tester.tap(
      find.byKey(const Key('open-group-alternative-$_optionId')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('accept-group-detail-alternative-$_optionId')),
    );
    await tester.pumpAndSettle();
    expect(fixture.accepted, 0);
    await tester.tap(find.text('Chốt lịch'));
    await tester.pumpAndSettle();
    expect(fixture.accepted, 1);
    expect(find.byKey(const Key('open-group-active-plan')), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-group-replan')));
    await tester.pumpAndSettle();
    expect(changes, 1);
    expect(openings, 0);
    await tester.tap(find.byKey(const Key('open-group-planner')));
    await tester.pumpAndSettle();
    expect(openings, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a failed fetch offers retry without claiming there is no plan', (
    tester,
  ) async {
    await _PlansFixture(role: 'leader', fail: true).mount(tester);
    expect(find.byType(GroupProblem), findsOneWidget);
    expect(find.textContaining('Nhóm trưởng chưa chốt'), findsNothing);
    expect(find.byKey(const Key('open-group-planner')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
