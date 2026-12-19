import 'dart:async';
import 'dart:convert';

import 'package:davel_trace/app_state.dart';
import 'package:davel_trace/core/networking/api_client.dart';
import 'package:davel_trace/features/management/domain/models.dart';
import 'package:davel_trace/features/planning/data/planning_repository.dart';
import 'package:davel_trace/features/planning/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_management_repository.dart';

class _CountingManagement extends FakeManagementRepository {
  _CountingManagement() : super(seeded: true);
  int detailLoads = 0;
  @override
  Future<(Trip, ItineraryData, ExpenseSummaryData)> getTrip(String id) {
    detailLoads++;
    return super.getTrip(id);
  }
}

class _PendingPoiSearch extends FakeManagementRepository {
  final pendingSearch = Completer<List<PoiItem>>();

  @override
  Future<List<PoiItem>> searchPois(String query, {String? category}) =>
      pendingSearch.future;
}

class _Planning implements PlanningRepository, ItineraryLifecycleRepository {
  Completer<PlanningResult>? pending;
  int accepts = 0;
  static const alternative = PlanAlternative(
    id: 'server-alternative',
    profile: 'Cân bằng',
    activities: [],
    rank: 1,
    gatePassed: true,
    dataVersion: 'test',
    totalCost: 0,
    totalKm: 0,
    totalMinutes: 0,
  );
  @override
  Future<PlanningResult> requestPlan(Map<String, dynamic> request) async =>
      pending == null
      ? const PlanningResult(items: [alternative], requestId: 'request-trip-a')
      : pending!.future;
  @override
  Future<AcceptanceSummary> accept(String itineraryId, String key) async {
    accepts++;
    return AcceptanceSummary(
      id: 'accepted-trip-a',
      versionId: 'version-a',
      selectedAt: DateTime(2026),
    );
  }

  @override
  Future<void> logExpense(String tripId, Map<String, dynamic> expense) async {}
  @override
  Future<List<ItineraryVersionSummary>> history(String tripId) async => [];
  @override
  Future<void> activateVersion(String versionId, String key) async {}
  @override
  Future<PlanningResult> replan(
    String tripId,
    String sourceVersionId,
    String key, {
    List<String> completedActivityIds = const [],
    List<String> skippedActivityIds = const [],
    String? currentPoiId,
    String? remainingFrom,
    Map<String, double>? currentLocation,
    Map<String, dynamic> changedConstraints = const {},
    bool includeCurrentStop = false,
  }) => requestPlan({});
}

const _tripB = {
  'title': 'Chuyến thứ hai',
  'start_date': '2026-11-18',
  'end_date': '2026-11-19',
  'travelers': 2,
  'budget_vnd': 3000000,
  'transport': 'car',
  'day_start': '08:00:00',
  'day_end': '18:00:00',
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('pending search can finish after app state is disposed', () async {
    final repository = _PendingPoiSearch();
    final state = AppState(repository);
    final search = state.searchPois('Cầu Rồng');
    state.dispose();
    repository.pendingSearch.complete([]);
    expect(await search, isEmpty);
  });

  test('replan forwards the one-shot fix and changed constraints', () async {
    late Map<String, dynamic> payload;
    final client = MockClient((request) async {
      expect(request.url.path, '/v1/trips/trip-1/replans');
      expect(request.headers['Idempotency-Key'], 'replan-1');
      payload = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response('{"alternatives":[]}', 200);
    });
    final planning = HttpPlanningRepository(
      ApiClient(client: client, baseUrl: 'http://example.test'),
    );
    const fix = {'lat': 16.05, 'lon': 108.2, 'accuracy_m': 5.0};
    await planning.replan(
      'trip-1',
      'version-1',
      'replan-1',
      remainingFrom: '2026-10-18T10:30:00+07:00',
      currentLocation: fix,
      changedConstraints: {
        'must_visit_override': ['bridge'],
      },
    );

    expect(payload['remaining_from'], '2026-10-18T10:30:00+07:00');
    expect(payload['current_location'], fix);
    expect(payload['changed_constraints'], {
      'must_visit_override': ['bridge'],
    });
  });

  test(
    'planning publishes the response without a diagnostic API request',
    () async {
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        return http.Response(
          jsonEncode({
            'request_id': 'request-1',
            'status': 'completed',
            'alternatives': [
              {
                'alternative_id': 'alternative-1',
                'plan': {
                  'activities': [
                    {'poi_id': 'bridge', 'name': 'Cầu Rồng'},
                  ],
                },
              },
            ],
          }),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final state = AppState(
        _CountingManagement(),
        planningRepository: HttpPlanningRepository(ApiClient(client: client)),
      );
      addTearDown(state.dispose);
      await state.initialize();
      await state.requestPlan();

      expect(paths, ['/v1/trips/trip-1/planning-requests']);
      expect(state.isPlanning, isFalse);
      expect(
        state.planAlternatives.single.activities.single['name'],
        'Cầu Rồng',
      );
    },
  );

  test(
    'changing trips clears alternatives and cannot accept a previous trip plan',
    () async {
      final planner = _Planning();
      final state = AppState(
        _CountingManagement(),
        planningRepository: planner,
      );
      await state.initialize();
      await state.requestPlan();
      expect(state.currentPlanningRequestId, 'request-trip-a');
      await state.createTrip(_tripB);
      expect(state.activeTrip?.id, 'trip-2');
      expect(state.activeAlternative, isNull);
      expect(state.currentPlanningRequestId, isNull);
      await state.acceptAlternative(_Planning.alternative);
      expect(planner.accepts, 0);
      state.dispose();
    },
  );

  test('late planning results cannot populate a different trip', () async {
    final planner = _Planning()..pending = Completer<PlanningResult>();
    final state = AppState(_CountingManagement(), planningRepository: planner);
    await state.initialize();
    final request = state.requestPlan();
    await state.createTrip(_tripB);
    planner.pending!.complete(
      const PlanningResult(
        items: [_Planning.alternative],
        requestId: 'old-request',
      ),
    );
    await request;
    expect(state.activeTrip?.id, 'trip-2');
    expect(
      state.planAlternatives.any((p) => p.id == 'server-alternative'),
      isFalse,
    );
    expect(state.currentPlanningRequestId, isNull);
    expect(state.isPlanning, isFalse);
    state.dispose();
  });

  test(
    'accepting and activating a saved version reload the displayed itinerary',
    () async {
      final management = _CountingManagement();
      final state = AppState(management, planningRepository: _Planning());
      await state.initialize();
      final initialLoads = management.detailLoads;
      await state.requestPlan();
      await state.acceptAlternative(_Planning.alternative);
      expect(state.acceptance?.id, 'accepted-trip-a');
      expect(management.detailLoads, initialLoads + 1);
      await state.activateItineraryVersion(
        ItineraryVersionSummary(
          id: 'old-version',
          ordinal: 1,
          active: false,
          dataVersion: 'test',
          createdAt: DateTime(2026),
          reason: 'accept',
        ),
      );
      expect(management.detailLoads, initialLoads + 2);
      state.dispose();
    },
  );

  test('late planning response after sign out/dispose is ignored', () async {
    final planner = _Planning()..pending = Completer<PlanningResult>();
    final state = AppState(_CountingManagement(), planningRepository: planner);
    await state.initialize();
    final request = state.requestPlan();
    state.clearForSignOut();
    state.dispose();
    planner.pending!.complete(
      const PlanningResult(items: [_Planning.alternative]),
    );
    await request;
    expect(state.activeAlternative, isNull);
    expect(state.currentPlanningRequestId, isNull);
  });
}
