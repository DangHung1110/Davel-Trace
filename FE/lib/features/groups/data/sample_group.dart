import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../management/management.dart';
import 'group_repository.dart';
import 'split_shares.dart';

// A separate data set for each demo session.
// No transport or credentials are shared with the live API.
class SampleGroupClient extends http.BaseClient {
  static const names = ['Minh An', 'Thảo Vy', 'Hà Mi', 'Quốc Đạt'];
  static const ids = ['an', 'vy', 'mi', 'dat'];
  SampleGroupClient({
    DemoManagementRepository? catalog,
    this.interests,
    this.tripId = 'sample',
  }) : catalog = catalog ?? DemoManagementRepository() {
    _detail['trip_id'] = tripId;
    if (tripId == 'coast') {
      _detail.addAll({
        'title': 'Cuối tuần ở Mỹ Khê',
        'start_date': '2026-05-09',
        'end_date': '2026-05-10',
      });
    }
    if (tripId == 'food') {
      _detail.addAll({
        'title': 'Ăn gì ở Đà Nẵng?',
        'start_date': '2026-06-13',
        'end_date': '2026-06-13',
      });
    }
  }
  final String tripId;
  String? _cover;
  late final _others = [
    for (final id in ['coast', 'food'])
      SampleGroupClient(catalog: catalog, interests: interests, tripId: id),
  ];
  Json get _summary => {
    for (final key in [
      'trip_id',
      'title',
      'start_date',
      'end_date',
      'traveler_count',
      'role',
      'cover_id',
    ])
      key: _detail[key],
  };
  final DemoManagementRepository catalog;
  final List<String> Function()? interests;
  int _serial = 0;
  String get _id => 'local-${++_serial}';
  final _processed = <String>{};
  final _history = <String, List<Json>>{};
  final Json _detail = {
    'sample': true,
    'read_only': false,
    'trip_id': 'sample',
    'title': 'Đà Nẵng cùng bạn bè',
    'role': 'member',
    'member_id': 'an',
    'traveler_count': 4,
    'start_date': '2026-03-14',
    'end_date': '2026-03-16',
    'budget_vnd': 4000000,
    'members': [
      for (final (i, id) in ids.indexed)
        {
          'id': id,
          'display_name': names[i],
          'role': i == 1 ? 'leader' : 'member',
          'active': true,
        },
    ],
    'suggestions': [
      {
        'id': 'bridge',
        'poi_id': 'demo-dragon-bridge',
        'title': 'Cầu Rồng',
        'kind': 'place',
        'member_id': 'vy',
        'votes': 2,
      },
      {
        'id': 'market',
        'poi_id': 'han-market',
        'title': 'Chợ Hàn',
        'kind': 'place',
        'member_id': 'mi',
        'votes': 4,
        'voted': true,
      },
    ],
    'fund': {
      'demo_payment_available': true,
      'contributed_vnd': 2000000,
      'spent_vnd': 650000,
      'balance_vnd': 1350000,
      'contributions': [
        for (final id in ids)
          {
            'kind': 'contribution',
            'label': 'Đóng quỹ',
            'id': 'fund-$id',
            'payer_id': id,
            'amount_vnd': 500000,
          },
      ],
    },
    'balance': {'vy': 60000, 'an': -60000},
    'spent_vnd': 770000,
    'expenses': [
      {
        'id': 'lunch',
        'label': 'Bữa trưa ở Mỹ Khê',
        'amount_vnd': 650000,
        'source': 'fund',
        'payer_id': 'vy',
        'member_ids': ids,
        'split': splitShares(650000, ids),
      },
      {
        'id': 'taxi',
        'label': 'Taxi về khách sạn',
        'payer_id': 'vy',
        'member_ids': ['vy', 'an'],
        'amount_vnd': 120000,
        'split': splitShares(120000, ['vy', 'an']),
      },
    ],
  };
  final Json _plans = {
    'round': {
      'id': 'weekend',
      'my_vote': 'balanced',
      'alternatives': [
        for (final (i, profile) in ['balanced', 'relaxed', 'budget'].indexed)
          {
            'id': profile,
            'profile': profile,
            'rank': i + 1,
            'vote_count': [2, 1, 1][i],
            'total_cost_vnd': [870000, 780000, 460000][i],
            'total_km': [8, 6, 4][i],
            'activities': [
              {
                'name': ['Bảo tàng Chăm', 'Biển Mỹ Khê', 'Chợ Hàn'][i],
                'start': '09:00',
                'end': '10:00',
                'day': 1,
              },
            ],
          },
      ],
    },
  };
  final Json _chat = {
    'items': [
      for (final (i, msg) in [
        'Hẹn nhau ở lối xuống biển Mỹ Khê nhé!',
        'Mình tới trong 12 phút nữa.',
        'Mình đang ở bên kia cầu.',
      ].indexed)
        {
          'id': 'message-$i',
          'kind': 'text',
          'text': msg,
          'display_name': names[[1, 0, 3][i]],
          'member_id': ids[[1, 0, 3][i]],
          'created_at': '2026-03-14T09:3$i:00',
        },
    ],
  };

  String get _base => '/v1/trip-groups/$tripId';
  List<Json> get _suggestions => jsonObjects(_detail['suggestions']);
  List<Json> get _messages => jsonObjects(_chat['items']);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final raw = await request.finalize().bytesToString();
    final body = raw.isEmpty
        ? <String, dynamic>{}
        : jsonObject(jsonDecode(raw));
    http.StreamedResponse reply(Json value, int status) =>
        http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode(value))),
          status,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
    try {
      final result = await _handle(request, body);
      return reply(result, 200);
    } on FormatException catch (error) {
      return reply({'message': error.message}, 422);
    }
  }

  Future<Json> _handle(http.BaseRequest request, Json body) async {
    final uri = request.url;
    final method = request.method;
    final path = uri.path;
    if (path.startsWith('/v1/pois') && method == 'GET') {
      final places = await catalog.searchPois(uri.queryParameters['q'] ?? '');
      final items = [
        for (final p in places)
          {
            'poi_id': p.id,
            'name': p.name,
            'type': p.type,
            'lat': p.latitude,
            'lon': p.longitude,
            'source': p.source,
            'verified': false,
          },
      ];
      if (path == '/v1/pois') return {'items': items};
      return items.firstWhere(
        (p) => p['poi_id'] == uri.pathSegments.last,
        orElse: () => throw const FormatException('Không tìm thấy điểm mẫu.'),
      );
    }
    if (tripId == 'sample') {
      if (path == '/v1/trip-groups' && method == 'GET') {
        return {
          'items': [_summary, for (final trip in _others) trip._summary],
        };
      }
      for (final trip in _others) {
        if (path == trip._base || path.startsWith('${trip._base}/')) {
          return trip._handle(request, body);
        }
      }
    }
    if (path != _base && !path.startsWith('$_base/')) {
      throw const FormatException('Ngoài phạm vi chuyến mẫu.');
    }
    final route = path.substring(_base.length);
    final segments = route.split('/');
    final id = segments.length > 2 ? segments[2] : '';
    switch ('$method $route') {
      case 'GET ':
        return _detail;
      case 'GET /cover':
        return {'jpeg': _cover};
      case 'PUT /cover':
        _cover = body['jpeg'] as String?;
        _detail['cover_id'] = body['preset'] ?? (_cover == null ? null : _id);
        return {'cover_id': _detail['cover_id']};
      case 'GET /plans':
        return _plans;
      case 'GET /chat':
        return _chat;
      case 'PUT /plans/weekend/vote':
        final round = jsonObject(_plans['round']);
        final options = jsonObjects(round['alternatives']);
        final next = body['alternative_id'];
        if (next != null && !options.any((p) => p['id'] == next)) {
          throw const FormatException('Phương án không tồn tại.');
        }
        for (final option in options) {
          final key = option['id'];
          option['vote_count'] =
              integerField(option, 'vote_count') -
              (key == round['my_vote'] ? 1 : 0) +
              (key == next ? 1 : 0);
        }
        _plans['round'] = {...round, 'alternatives': options, 'my_vote': next};
        return _plans;
      case 'POST /chat':
        final messages = _messages;
        final reply = messages
            .where((m) => m['id'] == body['reply_to_id'])
            .firstOrNull;
        final poi = body['poi_id'];
        final row = <String, dynamic>{
          ...body,
          'id': _id,
          'kind': poi == null ? 'text' : 'meeting',
          'display_name': names.first,
          'member_id': ids.first,
          'created_at': DateTime.now().toUtc().toIso8601String(),
          if (reply != null)
            'reply': {'id': reply['id'], 'text': reply['text']},
          if (poi is String)
            'place_name': (await catalog.getPoiDetails(poi)).name,
        };
        _chat['items'] = [row, ...messages];
        return row;
      case 'POST /suggestions/interpret':
        final lines = textField(body, 'text')
            .split(RegExp(r'[,;\n]+'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty);
        return {
          'items': [
            for (final line in lines) {'kind': 'interest', 'title': line},
          ],
        };
      case 'POST /suggestions':
      case 'POST /suggestions/bulk':
        final rows = _suggestions;
        final items = route.endsWith('/bulk')
            ? jsonObjects(body['items'])
            : [body];
        for (final item in items) {
          final fromProfile = item['use_profile'] == true;
          final prefs = interests?.call() ?? [];
          if (fromProfile && prefs.isEmpty) {
            throw const FormatException('Hãy chọn sở thích trong hồ sơ trước.');
          }
          rows.insert(0, {
            ...item,
            'id': _id,
            'member_id': ids.first,
            'votes': 0,
            'voted': false,
            if (fromProfile) 'notes': prefs.join(', '),
          });
        }
        _detail['suggestions'] = rows;
        return _detail;
    }
    if (route.startsWith('/suggestions/')) {
      final rows = _suggestions;
      final item = rows.firstWhere(
        (s) => s['id'] == id,
        orElse: () => throw const FormatException('Không tìm thấy đề xuất.'),
      );
      if (method == 'DELETE' && item['member_id'] == ids.first) {
        rows.remove(item);
      } else if (method == 'PUT' && route.endsWith('/vote')) {
        final enabled = body['enabled'] == true;
        if (enabled != (item['voted'] == true)) {
          item['votes'] = integerField(item, 'votes') + (enabled ? 1 : -1);
        }
        item['voted'] = enabled;
      } else {
        throw const FormatException('Không thể sửa đề xuất này.');
      }
      _detail['suggestions'] = rows;
      return _detail;
    }
    if (method == 'GET' && route.endsWith('/history')) {
      return {
        'items':
            _history[id] ??
            [
              {'action': 'created', 'created_at': '2026-03-14'},
            ],
      };
    }
    if (route.startsWith('/expenses') ||
        route.startsWith('/fund/contributions')) {
      final key = request.headers['Idempotency-Key'];
      if (key != null && _processed.contains(key)) return _detail;
      _record(method, route, body);
      if (key != null) _processed.add(key);
      return _detail;
    }
    throw const FormatException('Tính năng này cần tài khoản.');
  }

  void _record(String method, String route, Json body) {
    final fund = jsonObject(_detail['fund']);
    final deposits = jsonObjects(fund['contributions']);
    final expenses = jsonObjects(_detail['expenses']);
    final creating = method == 'POST';
    final id = creating ? _id : route.split('/').last;
    final deposit =
        route.startsWith('/fund/') || deposits.any((e) => e['id'] == id);
    final entries = deposit ? deposits : expenses;
    final index = entries.indexWhere((e) => e['id'] == id);
    if (!creating && (index < 0 || entries[index]['author_id'] != ids.first)) {
      throw const FormatException('Chỉ có thể sửa khoản bạn đã tạo.');
    }
    if (method == 'DELETE') {
      entries.removeAt(index);
    } else {
      final old = creating ? <String, dynamic>{} : entries[index];
      final entry = {
        ...old,
        ...body,
        'author_id': ids.first,
        'id': id,
        'version': integerField(old, 'version') + 1,
        if (deposit) ...{
          'kind': 'contribution',
          'payer_id': body['member_id'] ?? old['payer_id'],
          'label': 'Đóng quỹ',
          'created_at': old['created_at'] ?? DateTime.now().toIso8601String(),
        },
      };
      if (integerField(entry, 'amount_vnd') <= 0 ||
          !ids.contains(entry['payer_id'])) {
        throw const FormatException('Kiểm tra người trả và số tiền.');
      }
      if (creating) {
        entries.insert(0, entry);
      } else {
        entries[index] = entry;
      }
    }
    final contributed = deposits.fold<int>(
      0,
      (sum, row) => sum + integerField(row, 'amount_vnd'),
    );
    var spent = 0, fromFund = 0;
    final balance = {for (final id in ids) id: 0};
    for (final item in expenses) {
      final amount = integerField(item, 'amount_vnd');
      final payer = textField(item, 'payer_id');
      final members = List<String>.from(item['member_ids'] as List);
      if (members.isEmpty || !members.every(ids.contains)) {
        throw const FormatException('Hãy chọn người cùng chia.');
      }
      if (item['kind'] != 'settlement') spent += amount;
      if (item['source'] == 'fund') {
        fromFund += amount;
        continue;
      }
      balance[payer] = balance[payer]! + amount;
      for (final share in splitShares(amount, members).entries) {
        balance[share.key] = balance[share.key]! - share.value;
      }
    }
    if (fromFund > contributed) {
      throw const FormatException('Số dư quỹ không đủ cho khoản chi này.');
    }
    _detail.addAll({
      'expenses': expenses,
      'spent_vnd': spent,
      'balance': balance,
      'fund': {
        ...fund,
        'contributions': deposits,
        'contributed_vnd': contributed,
        'spent_vnd': fromFund,
        'balance_vnd': contributed - fromFund,
      },
    });
    (_history[id] ??= []).insert(0, {
      'action': creating
          ? 'created'
          : method == 'DELETE'
          ? 'deleted'
          : 'updated',
      'created_at': DateTime.now().toIso8601String(),
    });
  }
}
