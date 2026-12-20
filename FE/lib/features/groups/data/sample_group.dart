import 'dart:convert';

import 'package:http/http.dart' as http;

// Read-only local responses for the same screens used by signed-in groups.
// No transport or credentials are shared with the live API.
class SampleGroupClient extends http.BaseClient {
  static const names = ['Minh An', 'Thảo Vy', 'Hà Mi', 'Quốc Đạt'];
  static const ids = ['an', 'vy', 'mi', 'dat'];
  static final _detail = {
    'sample': true,
    'read_only': true,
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
        'title': 'Cầu Rồng',
        'kind': 'place',
        'member_id': 'vy',
        'votes': 2,
      },
      {
        'id': 'market',
        'title': 'Chợ Hàn',
        'kind': 'place',
        'member_id': 'mi',
        'votes': 4,
        'voted': true,
      },
    ],
    'fund': {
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
      },
      {
        'id': 'taxi',
        'label': 'Taxi về khách sạn',
        'payer_id': 'vy',
        'member_ids': ['vy', 'an'],
        'amount_vnd': 120000,
      },
    ],
  };
  static final _plans = {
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
  static final _chat = {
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
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final data = request.method != 'GET'
        ? null
        : switch (request.url.path) {
            '/v1/trip-groups/sample' => _detail,
            '/v1/trip-groups/sample/plans' => _plans,
            '/v1/trip-groups/sample/chat' => _chat,
            final path
                when path.startsWith('/v1/trip-groups/sample/expenses/') &&
                    path.endsWith('/history') =>
              {
                'items': [
                  {'action': 'created', 'created_at': '2026-03-14'},
                ],
              },
            _ => null,
          };
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(data))),
      data == null ? 404 : 200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
}
