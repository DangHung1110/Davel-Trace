import '../../../core/errors/api_exception.dart';
import '../../../core/networking/api_client.dart';
import '../../management/domain/models.dart';

typedef Json = Map<String, dynamic>;

Json jsonObject(Object? value) => value is Map ? Json.from(value) : {};
List<Json> jsonObjects(Object? value) =>
    value is List ? value.whereType<Map>().map(Json.from).toList() : [];
String textField(Json value, String key) => value[key]?.toString() ?? '';
int integerField(Json value, String key) => (value[key] as num?)?.round() ?? 0;

class GroupRepository {
  const GroupRepository(this.api);

  final ApiClient api;

  String? get accessToken => api.accessToken;
  String get baseUrl => api.baseUrl;

  static const _base = '/v1/trip-groups';

  Future<List<Json>> list() async =>
      jsonObjects(jsonObject(await api.get(_base))['items']);

  Future<String?> cover(String trip) async =>
      jsonObject(await api.get('$_base/$trip/cover'))['jpeg'] as String?;

  Future<void> setCover(String trip, String? jpeg, {String? preset}) async {
    await api.put('$_base/$trip/cover', body: {'jpeg': jpeg, 'preset': preset});
  }

  Future<Json> enable(String trip) async =>
      jsonObject(await api.put('$_base/$trip'));

  Future<Json> join(String code, String displayName) async => jsonObject(
    await api.post(
      '$_base/join',
      body: {
        'code': code,
        if (displayName.isNotEmpty) 'display_name': displayName,
      },
    ),
  );

  Future<Json> get(String trip, [String path = '']) async =>
      jsonObject(await api.get('$_base/$trip$path'));

  Future<void> acceptPlan(String alternativeId) async {
    await api.post(
      '/v1/itinerary-alternatives/$alternativeId/accept',
      headers: {'Idempotency-Key': 'group-accept-$alternativeId'},
    );
  }

  Future<void> keepPlanPlace(
    String trip,
    String requestId,
    String poiId,
    String key,
  ) async {
    final source = jsonObject(
      await api.get('/v1/planning-requests/$requestId'),
    );
    if (source['trip_id'] != trip) {
      throw const ApiException(
        'PLAN_CHANGED',
        'Phương án đã thay đổi. Hãy mở phương án mới.',
      );
    }
    final constraints = jsonObject(source['constraint_overrides']);
    final earlier = constraints['must_visit_override'];
    final overrides = {
      ...constraints,
      'must_visit_override': {
        if (earlier is List) ...earlier.whereType<String>(),
        poiId,
      }.toList(),
    };
    final replan = source['request_kind'] == 'replan';
    final remaining = jsonObject(source['remaining_context']);
    final result = jsonObject(
      await api.post(
        '/v1/trips/$trip/${replan ? 'replans' : 'planning-requests'}',
        headers: {'Idempotency-Key': key},
        body: {
          'target_count': integerField(source, 'target_count').clamp(1, 5),
          if (replan) ...{
            'source_version_id': source['source_version_id'],
            'changed_constraints': overrides,
            for (final name in [
              'completed_activity_ids',
              'skipped_activity_ids',
              'remaining_from',
              'current_poi_id',
              'current_location',
              'include_current_stop',
              'unavailable_poi_ids',
            ])
              if (remaining[name] != null) name: remaining[name],
          } else
            'constraint_overrides': overrides,
        },
      ),
    );
    if (jsonObjects(result['alternatives']).isEmpty) {
      throw const ApiException(
        'NO_FEASIBLE_PLAN',
        'Chưa tìm được phương án có điểm này.',
      );
    }
  }

  Future<Json> post(String trip, String path, [Json? body]) async =>
      jsonObject(await api.post('$_base/$trip$path', body: body));

  Future<Json> put(String trip, String path, Json body) async =>
      jsonObject(await api.put('$_base/$trip$path', body: body));

  Future<Json> patch(String trip, String path, Json body) async =>
      jsonObject(await api.patch('$_base/$trip$path', body: body));

  Future<Json> createExpense(String trip, Json body, String key) async =>
      jsonObject(
        await api.post(
          '$_base/$trip/expenses',
          body: body,
          headers: {'Idempotency-Key': key},
        ),
      );

  Future<Json> createFundContribution(
    String trip,
    Json body,
    String key,
  ) async => jsonObject(
    await api.post(
      '$_base/$trip/fund/contributions',
      body: body,
      headers: {'Idempotency-Key': key},
    ),
  );

  Future<Json> updateFundContribution(
    String trip,
    String contribution,
    Json body,
  ) => patch(trip, '/fund/contributions/$contribution', body);

  Future<Json> delete(String trip, String path) async =>
      jsonObject(await api.delete('$_base/$trip$path'));

  Future<void> deleteGroup(String trip) async {
    await api.delete('$_base/$trip');
  }

  Future<Json> chat(String trip, {String? before}) async => jsonObject(
    await api.get(
      '$_base/$trip/chat',
      query: {'limit': '30', 'before': ?before},
    ),
  );

  Future<List<PoiItem>> places(String query) async {
    final response = jsonObject(
      await api.get('/v1/pois', query: {'q': query, 'limit': '15'}),
    );
    return jsonObjects(response['items']).map(PoiItem.fromJson).toList();
  }

  Future<PoiItem> place(String id) async => PoiItem.fromJson(
    jsonObject(await api.get('/v1/pois/${Uri.encodeComponent(id)}')),
  );
}
