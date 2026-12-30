import 'dart:convert';

import 'package:davel_trace/core/errors/api_exception.dart';
import 'package:davel_trace/core/networking/api_client.dart';
import 'package:davel_trace/features/groups/data/group_repository.dart';
import 'package:davel_trace/features/groups/presentation/group_chat_screen.dart';
import 'package:davel_trace/features/groups/presentation/group_expenses_screen.dart';
import 'package:davel_trace/features/groups/presentation/group_people_screen.dart';
import 'package:davel_trace/features/groups/presentation/group_shared.dart';
import 'package:davel_trace/features/groups/presentation/group_suggestions_screen.dart';
import 'package:davel_trace/features/groups/presentation/group_trips_screen.dart';
import 'package:davel_trace/features/management/domain/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _trip = '/v1/trip-groups/trip';
const _contribution = {
  'id': 'entry',
  'author_id': 'leader',
  'payer_id': 'leader',
  'amount_vnd': 100000,
  'note': 'Khoản ban đầu',
  'version': 3,
};

Json _detail([Json extra = const {}]) => {
  'trip_id': 'trip',
  'role': 'leader',
  'member_id': 'leader',
  'members': [
    {'id': 'leader', 'display_name': 'Vân', 'active': true},
    {'id': 'debtor', 'display_name': 'An', 'active': true},
  ],
  'balance': {'leader': 70000, 'debtor': -70000},
  'fund': {
    'balance_vnd': 100000,
    'contributions': [_contribution],
  },
  ...extra,
};

http.Response _response(Json body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

GroupState _group(Future<http.Response> Function(http.Request) handler) {
  final group = GroupState(
    GroupRepository(
      ApiClient(baseUrl: 'https://groups.test', client: MockClient(handler)),
    ),
    'trip',
    _detail(),
  );
  addTearDown(group.dispose);
  return group;
}

void _viewport(WidgetTester tester, {bool enlarged = false}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = enlarged
      ? const Size(320, 680)
      : const Size(390, 844);
  tester.platformDispatcher.textScaleFactorTestValue = enlarged ? 2 : 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetViewInsets);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _open(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(MaterialApp(home: page));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 140);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test('shows service authorization and validation details when available', () {
    for (final status in [403, 422]) {
      expect(
        groupError(
          ApiException('ERROR', 'Lý do từ máy chủ', statusCode: status),
        ),
        'Lý do từ máy chủ',
      );
      expect(
        groupError(ApiException('ERROR', '  ', statusCode: status)),
        isNotEmpty,
      );
    }
    expect(
      groupError(
        const ApiException(
          'VALIDATION_ERROR',
          'du lieu khong hop le: member_ids, amount_vnd',
          statusCode: 422,
        ),
      ),
      'Kiểm tra lại thông tin rồi thử lại.',
    );
    expect(
      groupError(
        const ApiException('INTERNAL_ERROR', 'loi noi bo', statusCode: 500),
      ),
      'Hệ thống gặp sự cố. Hãy thử lại sau.',
    );
  });

  testWidgets('creditor sees self as recipient of a settlement', (
    tester,
  ) async {
    _viewport(tester);
    Json? submitted;
    final group = _group((request) async {
      if (request.method == 'POST') {
        submitted = jsonObject(jsonDecode(request.body));
      }
      return _response(_detail({'role': 'member'}));
    });
    group.update(_detail({'role': 'member'}));
    await _open(tester, GroupExpensesScreen(group: group));
    await _tap(tester, find.byKey(const Key('record-group-settlement')));
    final payer = find.byKey(const Key('group-expense-payer'));
    expect(
      find.descendant(of: payer, matching: find.text('An')),
      findsOneWidget,
    );
    await _tap(
      tester,
      find.byKey(const ValueKey('group-settlement-recipient-debtor')),
    );
    await _tap(tester, find.text('Vân').last);
    await tester.enterText(
      find.byKey(const Key('group-expense-amount')),
      '20000',
    );
    await _tap(tester, find.byKey(const Key('save-group-expense')));
    await _tap(tester, find.text('Ghi đã hoàn').last);
    expect(submitted, containsPair('payer_id', 'debtor'));
    expect(submitted, containsPair('member_ids', ['leader']));
    expect(submitted, containsPair('amount_vnd', 20000));
  });

  testWidgets(
    'repayment form shows matching Vietnamese payer validation copy',
    (tester) async {
      _viewport(tester);
      final detail = _detail({
        'members': [
          {
            'id': 'leader',
            'display_name': 'Vân',
            'role': 'owner',
            'active': true,
          },
        ],
        'balance': {'leader': 50000, 'debtor': -50000},
      });
      final group = _group((_) async => _response(detail));
      group.update(detail);
      await _open(tester, GroupExpensesScreen(group: group));
      await _tap(tester, find.byKey(const Key('record-group-settlement')));
      await _tap(tester, find.byKey(const Key('save-group-expense')));
      expect(find.text('Chọn người đã hoàn.'), findsOneWidget);
      expect(find.text('Chọn người đã trả.'), findsNothing);
    },
  );

  testWidgets(
    'edits a contribution with its version and original contributor',
    (tester) async {
      _viewport(tester);
      Json? submitted;
      final group = _group((request) async {
        if (request.method == 'PATCH') {
          expect(request.url.path, '$_trip/fund/contributions/entry');
          submitted = jsonObject(jsonDecode(request.body));
        }
        return _response(_detail());
      });
      await _open(tester, GroupExpensesScreen(group: group));
      await _tap(tester, find.byKey(const Key('view-group-contributions')));
      await _tap(tester, find.byTooltip('Tùy chọn khoản đóng quỹ'));
      await _tap(tester, find.text('Sửa khoản đóng quỹ'));
      final amount = find.byKey(const Key('group-contribution-amount'));
      expect(tester.widget<TextFormField>(amount).controller!.text, '100000');
      expect(find.text('Người đóng · Vân'), findsOneWidget);
      await tester.enterText(amount, '125000');
      await _tap(tester, find.byKey(const Key('save-group-contribution')));
      expect(submitted, {
        'amount_vnd': 125000,
        'note': 'Khoản ban đầu',
        'version': 3,
      });
    },
  );

  testWidgets('keeps an expense key on retry and rotates it after editing', (
    tester,
  ) async {
    _viewport(tester);
    final keys = <String?>[];
    final group = _group((request) async {
      if (request.method == 'POST') {
        keys.add(request.headers['idempotency-key']);
        return _response({
          'message': 'Chưa ghi được.',
          'error': 'VALIDATION_ERROR',
        }, 422);
      }
      return _response(_detail());
    });
    await _open(tester, GroupExpensesScreen(group: group));
    await _tap(tester, find.byKey(const Key('add-group-expense')));
    await tester.enterText(
      find.byKey(const Key('group-expense-name')),
      'Bữa trưa',
    );
    final amount = find.byKey(const Key('group-expense-amount'));
    await tester.enterText(amount, '25000');
    final save = find.byKey(const Key('save-group-expense'));
    await _tap(tester, save);
    expect(find.text('Chưa ghi được.'), findsOneWidget);
    await _tap(tester, save);
    await _tap(tester, amount);
    await tester.enterText(amount, '30000');
    await _tap(tester, save);
    expect(keys, hasLength(3));
    expect(keys.first, isNotEmpty);
    expect(keys[0], keys[1]);
    expect(keys[2], isNot(keys[1]));
  });

  testWidgets(
    'AI import remains reachable with the keyboard and selects a resolved item',
    (tester) async {
      _viewport(tester, enlarged: true);
      Json? submitted;
      final group = _group((request) async {
        if (request.url.path.endsWith('/interpret')) {
          return _response({
            'items': [
              {
                'kind': 'place',
                'title': 'Bảo tàng',
                'candidates': [
                  {'poi_id': 'cham', 'name': 'Bảo tàng Chăm'},
                ],
              },
            ],
          });
        }
        if (request.url.path.endsWith('/bulk')) {
          submitted = jsonObject(jsonDecode(request.body));
        }
        return _response(_detail());
      });
      await _open(tester, GroupSuggestionsScreen(group: group));
      await _tap(tester, find.byKey(const Key('open-group-text-idea')));
      final submit = find.byKey(const Key('submit-group-text-idea'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      await tester.pumpAndSettle();
      expect(tester.getRect(submit).bottom, lessThanOrEqualTo(460));
      await _tap(tester, submit);
      expect(find.text('Nhập góp ý có ít nhất 3 ký tự.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('group-text-idea')),
        'Đến bảo tàng',
      );
      tester.view.resetViewInsets();
      await _tap(tester, submit);
      await _tap(tester, find.byType(DropdownButtonFormField<String>));
      await _tap(tester, find.text('Bảo tàng Chăm').last);
      final checkbox = find.byKey(const ValueKey('include-group-text-idea-0'));
      expect(tester.widget<CheckboxListTile>(checkbox).value, isTrue);
      await _tap(tester, submit);
      expect(submitted?['items'], [
        {'kind': 'place', 'title': 'Bảo tàng Chăm', 'poi_id': 'cham'},
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'validates guest name and can create an invitation at 200 percent',
    (tester) async {
      _viewport(tester, enlarged: true);
      Json? guest;
      final group = _group((request) async {
        if (request.url.path.endsWith('/invites')) {
          return _response(
            request.method == 'POST'
                ? {'code': 'invite-code-123456'}
                : {'items': []},
          );
        }
        if (request.url.path.endsWith('/guests')) {
          guest = jsonObject(jsonDecode(request.body));
        }
        return _response(_detail());
      });
      await _open(tester, GroupPeopleScreen(group: group));
      await _tap(tester, find.byKey(const Key('add-group-guest')));
      await _tap(tester, find.text('Thêm người'));
      expect(find.text('Nhập tên người đi cùng.'), findsOneWidget);
      expect(guest, isNull);
      await tester.enterText(
        find.byKey(const Key('group-guest-name')),
        ' Thanh ',
      );
      await _tap(tester, find.text('Thêm người'));
      expect(find.text('Xác nhận thêm khách đi cùng?'), findsOneWidget);
      await _tap(tester, find.text('Xác nhận thêm'));
      expect(guest, {'display_name': 'Thanh'});
      await _tap(tester, find.byKey(const Key('create-group-invite')));
      expect(find.byKey(const Key('created-group-invite')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('place picker scrolls with the keyboard at 200 percent', (
    tester,
  ) async {
    _viewport(tester, enlarged: true);
    String? query;
    PoiItem? selected;
    final group = _group((request) async {
      query = request.url.queryParameters['q'];
      return _response({
        'items': [
          for (var index = 1; index <= 8; index++)
            {
              'poi_id': 'place-$index',
              'name': 'Bảo tàng $index',
              'type': 'museum',
              'lat': 16.06,
              'lon': 108.22,
            },
        ],
      });
    });
    await _open(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              selected = await Navigator.of(context).push<PoiItem>(
                MaterialPageRoute(
                  builder: (_) =>
                      GroupPlacePicker(repository: group.repository),
                ),
              );
            },
            child: const Text('Mở tìm kiếm'),
          ),
        ),
      ),
    );
    await _tap(tester, find.text('Mở tìm kiếm'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 450);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('group-place-search')),
      ' Bảo tàng ',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    final result = find.byKey(const ValueKey('group-place-place-8'));
    await tester.scrollUntilVisible(
      result,
      125,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await _tap(tester, result);
    expect(query, 'Bảo tàng');
    expect(selected?.id, 'place-8');
    expect(tester.takeException(), isNull);
  });

  testWidgets('chat reacts to group state and can pin and reply', (
    tester,
  ) async {
    _viewport(tester, enlarged: true);
    const message = {
      'id': 'meeting',
      'text': 'Mình sẽ đợi ở đây.',
      'kind': 'meeting',
      'poi_id': 'poi',
      'place_name': 'Bảo tàng Chăm',
      'member_id': 'debtor',
      'display_name': '',
      'created_at': '2026-12-01T07:00:00Z',
    };
    Json? reply;
    Json? pin;
    final group = _group((request) async {
      if (request.url.path.endsWith('/pinned-meeting')) {
        pin = jsonObject(jsonDecode(request.body));
        return _response({'pinned_meeting': message});
      }
      if (request.url.path.endsWith('/chat')) {
        if (request.method == 'POST') {
          reply = jsonObject(jsonDecode(request.body));
        }
        return _response(
          request.method == 'POST'
              ? {'id': 'reply', ...?reply}
              : {
                  'items': [message],
                },
        );
      }
      return _response(_detail());
    });
    await _open(tester, GroupChatScreen(group: group));
    expect(find.textContaining(RegExp(r'^ · ')), findsNothing);
    await _tap(tester, find.byTooltip('Tùy chọn tin nhắn'));
    await _tap(tester, find.text('Ghim điểm hẹn'));
    expect(pin, {'message_id': 'meeting'});
    expect(find.text('Điểm hẹn của nhóm'), findsOneWidget);
    await _tap(tester, find.byTooltip('Tùy chọn tin nhắn'));
    await _tap(tester, find.text('Trả lời'));
    final draft = find.byKey(const Key('group-chat-draft'));
    await tester.enterText(draft, 'Mình sẽ tới.');
    await _tap(tester, find.byKey(const Key('send-group-message')));
    expect(reply, {'text': 'Mình sẽ tới.', 'reply_to_id': 'meeting'});
    group.update(_detail({'read_only': true}));
    await tester.pumpAndSettle();
    expect(draft, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'polling extends the interval after failure and resets after success',
    (tester) async {
      var calls = 0;
      var failed = true;
      await _open(
        tester,
        GroupPolling(
          onRefresh: () async => calls++,
          hasFailure: () => failed,
          child: const SizedBox(),
        ),
      );
      await tester.pump(const Duration(seconds: 5));
      expect(calls, 1);
      await tester.pump(const Duration(seconds: 5));
      expect(calls, 1);
      failed = false;
      await tester.pump(const Duration(seconds: 5));
      expect(calls, 2);
      await tester.pump(const Duration(seconds: 5));
      expect(calls, 3);
    },
  );

  testWidgets(
    'GroupPlacePicker auto-searches while typing and draft meeting bar opens map on tap',
    (tester) async {
      _viewport(tester);
      String? lastQuery;
      final group = _group((request) async {
        if (request.url.path == '/v1/pois') {
          lastQuery = request.url.queryParameters['q'];
          return _response({
            'items': [
              {
                'poi_id': 'poi-dragon',
                'name': 'Cầu Rồng',
                'type': 'attraction',
                'lat': 16.0611,
                'lon': 108.2274,
                'verified': true,
              },
            ],
          });
        }
        if (request.url.path.endsWith('/chat')) {
          return _response({'items': []});
        }
        return _response(_detail());
      });
      await _open(tester, GroupChatScreen(group: group));
      await _tap(tester, find.byKey(const Key('attach-group-rendezvous')));
      await tester.enterText(
        find.byKey(const Key('group-place-search')),
        'cầu rồng',
      );
      // Do NOT press search button or Enter — debounce auto-searches while typing!
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(lastQuery, 'cầu rồng');
      await _tap(tester, find.byKey(const ValueKey('group-place-poi-dragon')));

      // Draft meeting bar shows Cầu Rồng and tapping it opens the 3D MapScreen!
      final draftBar = find.byKey(const Key('draft-meeting-place-map'));
      expect(draftBar, findsOneWidget);
      await _tap(tester, draftBar);
      expect(find.textContaining('Điểm hẹn · Cầu Rồng'), findsWidgets);
    },
  );

  testWidgets(
    'GroupTripScreen lets leader delete the group trip and notifies callback',
    (tester) async {
      _viewport(tester);
      var deletedOnServer = false;
      String? deletedCallbackId;
      final api = ApiClient(
        baseUrl: 'https://test.invalid',
        client: MockClient((request) async {
          if (request.method == 'DELETE' && request.url.path == _trip) {
            deletedOnServer = true;
            return http.Response('', 204);
          }
          if (request.url.path == '/v1/trip-groups') {
            return _response({
              'items': deletedOnServer
                  ? const []
                  : [
                      {
                        'trip_id': 'trip',
                        'title': 'Cuối tuần ở Đà Nẵng',
                        'start_date': '2026-12-31',
                        'end_date': '2027-01-01',
                        'traveler_count': 2,
                        'attendee_count': 2,
                        'role': 'leader',
                        'read_only': false,
                      },
                    ],
            });
          }
          if (request.url.path == '$_trip/plans') {
            return _response({'round': {}, 'active': {}});
          }
          return _response(
            _detail({
              'title': 'Cuối tuần ở Đà Nẵng',
              'start_date': '2026-12-31',
              'end_date': '2027-01-01',
              'traveler_count': 2,
              'attendee_count': 2,
            }),
          );
        }),
      );
      await _open(
        tester,
        GroupTripsScreen(
          api: api,
          ownedTrips: const [],
          openPlanning: (_) async {},
          onTripDeleted: (id) async => deletedCallbackId = id,
        ),
      );
      await _tap(tester, find.byKey(const ValueKey('open-group-trip')));
      expect(find.byIcon(Icons.refresh), findsNothing);
      expect(find.byKey(const Key('group-trip-menu')), findsOneWidget);
      expect(find.byKey(const ValueKey('leave-group-trip')), findsNothing);
      final deleteButton = find.byKey(const ValueKey('delete-group-trip'));
      await tester.scrollUntilVisible(
        deleteButton,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(tester, deleteButton);
      expect(find.text('Xóa chuyến nhóm?'), findsOneWidget);
      await _tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Xóa chuyến nhóm'),
        ),
      );
      expect(deletedOnServer, isTrue);
      expect(deletedCallbackId, 'trip');
      expect(find.byKey(const ValueKey('open-group-trip')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'GroupTripScreen lets non-leader member leave the group directly',
    (tester) async {
      _viewport(tester);
      var leftOnServer = false;
      final api = ApiClient(
        baseUrl: 'https://test.invalid',
        client: MockClient((request) async {
          if (request.method == 'DELETE' &&
              request.url.path == '$_trip/members/debtor') {
            leftOnServer = true;
            return http.Response('', 204);
          }
          if (request.url.path == '/v1/trip-groups') {
            return _response({
              'items': leftOnServer
                  ? const []
                  : [
                      {
                        'trip_id': 'trip',
                        'title': 'Cuối tuần ở Đà Nẵng',
                        'start_date': '2026-12-31',
                        'end_date': '2027-01-01',
                        'traveler_count': 2,
                        'attendee_count': 2,
                        'role': 'member',
                        'read_only': false,
                      },
                    ],
            });
          }
          if (request.url.path == '$_trip/plans') {
            return _response({'round': {}, 'active': {}});
          }
          return _response(
            _detail({
              'title': 'Cuối tuần ở Đà Nẵng',
              'start_date': '2026-12-31',
              'end_date': '2027-01-01',
              'traveler_count': 2,
              'attendee_count': 2,
              'role': 'member',
              'member_id': 'debtor',
            }),
          );
        }),
      );
      await _open(
        tester,
        GroupTripsScreen(
          api: api,
          ownedTrips: const [],
          openPlanning: (_) async {},
        ),
      );
      await _tap(tester, find.byKey(const ValueKey('open-group-trip')));
      expect(find.byKey(const Key('group-trip-menu')), findsOneWidget);
      expect(find.byKey(const ValueKey('delete-group-trip')), findsNothing);
      final leaveButton = find.byKey(const ValueKey('leave-group-trip'));
      await tester.scrollUntilVisible(
        leaveButton,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(tester, leaveButton);
      expect(find.text('Rời khỏi nhóm?'), findsOneWidget);
      await _tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Rời nhóm'),
        ),
      );
      expect(leftOnServer, isTrue);
      expect(find.byKey(const ValueKey('open-group-trip')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
