import 'dart:async';

import 'package:davel_trace/app.dart';
import 'package:davel_trace/app_state.dart';
import 'package:davel_trace/core/errors/api_exception.dart';
import 'package:davel_trace/features/itinerary/presentation/itinerary_screen.dart';
import 'package:davel_trace/features/itinerary/presentation/personal_replan_editor.dart';
import 'package:davel_trace/features/itinerary/presentation/planning_request_review.dart';
import 'package:davel_trace/features/management/data/management_repository.dart';
import 'package:davel_trace/features/management/domain/models.dart';
import 'package:davel_trace/features/map/domain/location_state.dart';
import 'package:davel_trace/features/map/presentation/planned_route_map.dart';
import 'package:davel_trace/features/map/presentation/widgets/map_canvas.dart';
import 'package:davel_trace/features/planning/data/planning_repository.dart';
import 'package:davel_trace/features/planning/domain/models.dart';
import 'package:davel_trace/features/planning/domain/plan_days.dart';
import 'package:davel_trace/features/shell/presentation/main_shell.dart';
import 'package:davel_trace/shared/widgets/ai_assistant_chat.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_management_repository.dart';

class _LifecyclePlanningRepository
    implements
        PlanningRepository,
        ItineraryLifecycleRepository,
        ItineraryPlanReader {
  final planningKeys = <String>[];
  final acceptanceKeys = <String>[];
  final replanKeys = <String>[];
  final replanInputs = <Map<String, dynamic>>[];
  final overrides = <Map<String, dynamic>>[];
  SavedItineraryPlan? savedPlan;
  PlanAlternative response = alternative;

  static const alternative = PlanAlternative(
    id: 'alternative-010',
    profile: 'Cân bằng',
    activities: [],
    rank: 1,
    gatePassed: true,
    dataVersion: 'danang-v1',
    totalCost: 100000,
    totalKm: 2,
    totalMinutes: 90,
  );

  @override
  Future<PlanningResult> requestPlan(Map<String, dynamic> request) async {
    planningKeys.add(request['_idempotency_key'] as String);
    overrides.add(
      Map<String, dynamic>.from(request['constraint_overrides'] as Map),
    );
    return PlanningResult(items: [response], requestId: 'request-010');
  }

  @override
  Future<AcceptanceSummary> accept(String itineraryId, String key) async {
    acceptanceKeys.add(key);
    return AcceptanceSummary(
      id: 'acceptance-010',
      versionId: 'version-010',
      selectedAt: DateTime.utc(2026, 11, 10),
    );
  }

  @override
  Future<List<ItineraryVersionSummary>> history(String tripId) async => [
    ItineraryVersionSummary(
      id: 'version-010',
      ordinal: 1,
      active: true,
      dataVersion: 'danang-v1',
      createdAt: DateTime.utc(2026, 11, 10),
      reason: 'accept',
    ),
  ];

  @override
  Future<void> activateVersion(String versionId, String key) async {}

  @override
  Future<SavedItineraryPlan> readVersion(String versionId) async => savedPlan!;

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
  }) async {
    replanKeys.add(key);
    replanInputs.add({
      'source_version_id': sourceVersionId,
      'completed_activity_ids': completedActivityIds,
      'skipped_activity_ids': skippedActivityIds,
      'current_poi_id': currentPoiId,
      'remaining_from': remainingFrom,
      'current_location': currentLocation,
      'changed_constraints': changedConstraints,
      'include_current_stop': includeCurrentStop,
    });
    return const PlanningResult(
      items: [alternative],
      requestId: 'replan-request-010',
    );
  }

  @override
  Future<void> logExpense(String tripId, Map<String, dynamic> expense) async {}
}

class _HotelManagement extends FakeManagementRepository
    implements LiveManagementRepository {
  _HotelManagement() : super(seeded: true);

  static const hotel = PoiItem(
    id: 'hotel-1',
    name: 'Khách sạn Biển',
    type: 'Khách sạn',
    latitude: 16.05,
    longitude: 108.22,
    verified: false,
  );

  @override
  String? activeTripId = 'trip-1';
  @override
  Future<void> setActiveTrip(Trip? trip) async => activeTripId = trip?.id;
  @override
  Future<List<PoiItem>> searchPois(String query, {String? category}) async {
    expect(category, 'lodging');
    return query == 'Biển' ? [hotel] : [];
  }

  @override
  Future<PoiItem> getPoiDetails(String id) async {
    expect(id, hotel.id);
    return hotel;
  }
}

class _PromptPlanningRepository extends _LifecyclePlanningRepository
    implements AiPlanningRepository {
  final prompts = <String>[];

  @override
  Future<Map<String, dynamic>> aiReadiness() async => {
    'available': true,
    'capabilities': {'interpretation': true},
  };

  @override
  Future<AiInterpretationProposal> interpret(String tripId, String text) async {
    prompts.add(text);
    if (prompts.length == 1) {
      throw const ApiException('LLM_UNAVAILABLE', 'AI tạm thời chưa phản hồi.');
    }
    return const AiInterpretationProposal(
      id: 'prompt-proposal',
      fields: {'traveler_count': 2, 'indicative_budget': 1500000},
      hardConstraints: {},
      softPreferences: {},
      assumptions: [],
      unresolved: [],
      provider: 'fixture',
      model: 'fixture',
      externalProcessing: false,
    );
  }

  @override
  Future<PlanExplanation> explain(String alternativeId) =>
      throw UnimplementedError();
}

class _OffTopicPlanningRepository extends _PromptPlanningRepository {
  @override
  Future<AiInterpretationProposal> interpret(
    String tripId,
    String text,
  ) async => AiInterpretationProposal.fromJson({
    'proposal_id': 'off-topic',
    'status': 'off_topic',
    'message': 'Mình chỉ hỗ trợ lên lịch và chỉnh chuyến du lịch Đà Nẵng.',
  });
}

class _SavedMapManagement extends _HotelManagement
    implements DraftRouteRepository {
  List<String>? routedIds;

  @override
  Future<PoiItem> getPoiDetails(String id) async =>
      id == _HotelManagement.hotel.id
      ? _HotelManagement.hotel
      : const PoiItem(
          id: 'bridge',
          name: 'Cầu Rồng',
          type: 'landmark',
          latitude: 16.0611,
          longitude: 108.2274,
          verified: true,
        );

  @override
  Future<RoutePreviewData> previewDraftRoute(
    String tripId,
    List<String> poiIds,
  ) {
    routedIds = poiIds;
    return previewRoute(tripId, const []);
  }
}

class _ReplanLocation implements MapLocationProvider {
  int reads = 0;

  @override
  Future<MapLocationResult> currentLocation() async {
    reads++;
    return const MapLocationResult(
      MapLocationStatus.located,
      location: MapLocation(
        latitude: 16.06,
        longitude: 108.21,
        accuracyMeters: 18,
      ),
    );
  }

  @override
  Stream<MapLocationResult> watchLocation() =>
      throw StateError('Expected a one-shot GPS fix.');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'personal replan only sends a fix after an explicit location request',
    (tester) async {
      final today = isoDate(
        DateTime.now().toUtc().add(const Duration(hours: 7)),
      );
      final trip = await _HotelManagement().updateTrip('trip-1', {
        'start_date': today,
        'end_date': today,
      });
      final location = _ReplanLocation();
      PersonalReplanInput? input;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  input = await showDialog<PersonalReplanInput>(
                    context: context,
                    builder: (_) => PersonalReplanEditor(
                      trip: trip,
                      locationProvider: location,
                    ),
                  ),
              child: const Text('Mở lập lại lịch'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở lập lại lịch'));
      await tester.pumpAndSettle();
      expect(location.reads, 0);
      await tester.tap(find.text('Dùng vị trí hiện tại'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tạo phương án'));
      await tester.pumpAndSettle();
      expect(location.reads, 1);
      expect(
        input?.remainingFrom,
        startsWith(
          '$today'
          'T',
        ),
      );
      expect(input?.remainingFrom, endsWith('+07:00'));
      expect(input?.currentLocation, {
        'lat': 16.06,
        'lon': 108.21,
        'accuracy_m': 18.0,
      });
    },
  );

  testWidgets('an off-topic prompt shows the notice and no review', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final planning = _OffTopicPlanningRepository();
    final state = AppState(_HotelManagement(), planningRepository: planning);
    addTearDown(() {
      AiChatHistory.instance.clearAll();
      state.dispose();
    });
    await state.initialize();
    await tester.pumpWidget(
      MaterialApp(home: PlanningScreen(state: state, startWithPrompt: true)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-assistant-chat-sheet')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('planning-ai-prompt')),
      'Giải bài tập toán giúp tôi',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('submit-planning-ai-prompt')));
    await tester.pumpAndSettle();
    expect(
      find.text('Mình chỉ hỗ trợ lên lịch và chỉnh chuyến du lịch Đà Nẵng.'),
      findsAtLeastNWidgets(1),
    );
    expect(find.byType(PlanningRequestReview), findsNothing);
    // Close chat sheet and verify planning button remains usable.
    await tester.tap(find.byTooltip('Đóng trợ lý AI'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('request-ai-interpretation')),
          )
          .onPressed,
      isNotNull,
    );
    expect(planning.planningKeys, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the unified AI chat sheet handles failure, retry, and detailed review cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final planning = _PromptPlanningRepository();
      final state = AppState(_HotelManagement(), planningRepository: planning);
      addTearDown(() {
        AiChatHistory.instance.clearAll();
        state.dispose();
      });
      await state.initialize();
      await tester.pumpWidget(
        MaterialApp(home: PlanningScreen(state: state, startWithPrompt: true)),
      );
      await tester.pumpAndSettle();

      Future<void> submitPrompt() async {
        final sheet = find.byKey(const Key('ai-assistant-chat-sheet'));
        expect(sheet, findsOneWidget);
        final confirm = find.byKey(const Key('submit-planning-ai-prompt'));
        expect(confirm, findsOneWidget);
        expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
        await tester.enterText(
          find.byKey(const Key('planning-ai-prompt')),
          '  Hai người đi với tổng ngân sách một triệu rưỡi.  ',
        );
        await tester.pump();
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await submitPrompt();
      expect(find.text('AI tạm thời chưa phản hồi.'), findsAtLeastNWidgets(1));
      expect(find.byType(PlanningRequestReview), findsNothing);

      // Retry right inside the same Messenger-style AI chat sheet
      await submitPrompt();
      final editBtn = find.byKey(const Key('edit-ai-proposal-chat'));
      await tester.ensureVisible(editBtn);
      await tester.pumpAndSettle();
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      expect(find.byType(PlanningRequestReview), findsOneWidget);
      expect(find.byKey(const Key('review-traveler_count')), findsNothing);
      expect(
        planning.prompts,
        List.filled(2, 'Hai người đi với tổng ngân sách một triệu rưỡi.'),
      );
      expect(planning.planningKeys, isEmpty);

      final save = find.byKey(const Key('save-planning-review'));
      await tester.scrollUntilVisible(
        save,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(save.hitTestable());
      await tester.pumpAndSettle();
      expect(planning.overrides.single['traveler_count'], isNull);
      expect(planning.overrides.single['indicative_budget'], 1500000);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reopens a saved planner route even when no manual stops exist', (
    tester,
  ) async {
    final management = _SavedMapManagement();
    final planning = _LifecyclePlanningRepository()
      ..savedPlan = SavedItineraryPlan.fromJson({
        'version_id': 'version-010',
        'trip_id': 'trip-1',
        'request': {
          'trip': {'start_date': '2026-10-17'},
        },
        'plan': {
          'activities': [
            {'poi_id': 'bridge', 'start': '08:00', 'end': '09:00', 'day': 1},
            {'poi_id': 'hotel-1', 'start': '09:30', 'end': '10:30', 'day': 1},
            {'poi_id': 'hotel-1', 'start': '10:00', 'end': '11:00', 'day': 2},
            {'poi_id': 'bridge', 'start': '11:30', 'end': '12:30', 'day': 2},
          ],
        },
      });
    final state = AppState(management, planningRepository: planning);
    addTearDown(state.dispose);
    await state.initialize();
    expect(state.itinerary?.activities, isEmpty);
    expect(state.savedPlanForSelectedDay?.versionId, 'version-010');
    expect(state.savedPlanForSelectedDay?.plan.activities, hasLength(2));
    await tester.pumpWidget(MaterialApp(home: MainShell(state: state)));
    await tester.tap(find.byKey(const Key('map-tab')));
    await tester.pumpAndSettle();

    final canvas = tester.widget<MapCanvas>(find.byType(MapCanvas));
    expect(canvas.stops.map((stop) => stop.title), [
      'Cầu Rồng',
      'Khách sạn Biển',
    ]);
    expect(management.routedIds, ['bridge', 'hotel-1']);
    expect(canvas.routePreview?.quality, 'road_route');
    expect(find.byKey(const Key('locate-user-button')), findsOneWidget);

    state.selectTripDate(DateTime(2026, 10, 18));
    await tester.pumpAndSettle();
    final nextDay = tester.widget<MapCanvas>(find.byType(MapCanvas));
    expect(nextDay.stops.map((stop) => stop.title), [
      'Khách sạn Biển',
      'Cầu Rồng',
    ]);
    expect(management.routedIds, ['hotel-1', 'bridge']);
  });

  test('relative activities in a day-two replan belong to day two', () {
    final plan = PlanAlternative.fromJson({
      'activities': [
        {'poi_id': 'bridge', 'day': 1},
      ],
      'window': {'day': 2},
    });
    expect(plan.daysInPlan, [2]);
    expect(plan.activitiesForDay(1), isEmpty);
    expect(plan.activitiesForDay(2).single['poi_id'], 'bridge');
  });

  testWidgets('a planned map retries and redraws only the chosen day', (
    tester,
  ) async {
    final management = _SavedMapManagement();
    var temporarilyUnavailable = true;
    await tester.pumpWidget(
      MaterialApp(
        home: PlannedRouteMap(
          plan: PlanAlternative.fromJson({
            'activities': [
              {'poi_id': 'bridge', 'day': 1},
              {'poi_id': 'hotel-1', 'day': 1},
              {'poi_id': 'hotel-1', 'day': 2},
              {'poi_id': 'bridge', 'day': 2},
            ],
          }),
          tripId: 'trip-1',
          repository: management,
          resolvePlace: (id) => temporarilyUnavailable
              ? Future.value(null)
              : management.getPoiDetails(id),
          title: 'Lộ trình dự kiến',
          onBack: () {},
          isDraft: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final retry = find.byKey(const Key('retry-plan-preview'));
    expect(retry, findsOneWidget);
    temporarilyUnavailable = false;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(management.routedIds, ['bridge', 'hotel-1']);
    await tester.tap(find.byKey(const Key('map-day-2')));
    await tester.pumpAndSettle();
    expect(management.routedIds, ['hotel-1', 'bridge']);
    final map = tester.widget<MapCanvas>(find.byType(MapCanvas));
    expect(map.stops.map((stop) => stop.title), ['Khách sạn Biển', 'Cầu Rồng']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('planning area and result evidence stay visible and editable', (
    tester,
  ) async {
    final management = _HotelManagement();
    final planning = _LifecyclePlanningRepository()
      ..response = PlanAlternative.fromJson({
        'id': 'with-evidence',
        'profile': 'experience',
        'total_cost': 380000,
        'passed': true,
        'access_fees': [
          {'name': 'Vé Sun World', 'vnd': 320000, 'day': 1},
        ],
        'segments': [
          {
            'transfers': [
              {
                'mode': 'cable_car',
                'name': 'Bà Nà',
                'runs': '08:00-16:30',
                'minutes': 20,
              },
            ],
          },
        ],
        'activity_match': [
          {'activity': 'tắm biển', 'status': 'outside_areas'},
        ],
        'warnings': ['Vé có thể thay đổi theo mùa.'],
        'must_visit_conflicts': [
          {
            'poi_id': 'beach',
            'name': 'Bãi biển',
            'rule': 'must_avoid',
            'can_override': true,
          },
          {
            'poi_id': 'seafood',
            'name': 'Quán hải sản',
            'rule': 'allergy',
            'can_override': false,
          },
        ],
      });
    final state = AppState(management, planningRepository: planning);
    await state.initialize();
    await tester.pumpWidget(MaterialApp(home: PlanningScreen(state: state)));
    final area = find.byKey(const Key('planning-area-hoi_an'));
    await tester.ensureVisible(area);
    await tester.pumpAndSettle();
    await tester.tap(area);
    await tester.pumpAndSettle();
    expect(state.activeTrip!.areas, ['hoi_an']);
    expect(tester.widget<FilterChip>(area).selected, isTrue);
    await tester.tap(area);
    await tester.pumpAndSettle();
    expect(state.activeTrip!.areas, isEmpty);

    final request = find.byKey(const Key('request-plan-button'));
    await tester.ensureVisible(request);
    await tester.tap(request);
    await tester.pumpAndSettle();
    final warning = find.text('Vé có thể thay đổi theo mùa.');
    await tester.scrollUntilVisible(warning, 180);
    expect(find.textContaining('Vé Sun World · Ngày 1 ·'), findsOneWidget);
    expect(find.textContaining('Giờ hoạt động 08:00-16:30'), findsOneWidget);
    expect(find.text('Ngoài khu vực đã chọn: tắm biển'), findsOneWidget);
    expect(warning, findsOneWidget);
    final keep = find.byKey(const Key('keep-place-with-evidence-beach'));
    await tester.ensureVisible(keep);
    await tester.pumpAndSettle();
    await tester.tap(keep.hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận'));
    await tester.pumpAndSettle();
    expect(planning.overrides.last['must_visit_override'], ['beach']);
    expect(
      find.byKey(const Key('keep-place-with-evidence-seafood')),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });

  testWidgets(
    'selecting, reopening and clearing a hotel changes each planning request',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final management = _HotelManagement();
      await management.updateTrip('trip-1', {
        'preference_overrides': {'outdoor_bias': -1.0},
      });
      final planning = _LifecyclePlanningRepository();
      final state = AppState(management, planningRepository: planning);
      await state.initialize();

      Future<void> tapKey(String key) async {
        final finder = find.byKey(Key(key));
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder.hitTestable());
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(MaterialApp(home: PlanningScreen(state: state)));
      await tester.pumpAndSettle();
      await tapKey('planning-hotel-button');
      await tester.enterText(
        find.byKey(const Key('hotel-search-field')),
        'Biển',
      );
      await tapKey('hotel-search-button');
      await tapKey('hotel-result-hotel-1');
      expect(find.text('Khách sạn Biển'), findsOneWidget);
      expect(management.trips.single.outdoorBias, -1.0);
      await tapKey('request-plan-button');
      await tapKey('request-plan-button');
      expect(planning.overrides, [
        {'base_poi_id': 'hotel-1'},
        {'base_poi_id': 'hotel-1'},
      ]);
      state.aiProposal = AiInterpretationProposal.fromJson({
        'proposal_id': 'proposal-1',
        'fields': {'traveler_count': 3},
      });
      await state.confirmAiProposalAndPlan();
      await tester.pumpAndSettle();
      expect(planning.overrides.last, {
        'traveler_count': 3,
        'base_poi_id': 'hotel-1',
      });

      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
      final reopened = AppState(management, planningRepository: planning);
      await reopened.initialize();
      await tester.pumpWidget(
        MaterialApp(home: PlanningScreen(state: reopened)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Khách sạn Biển'), findsOneWidget);
      await tapKey('planning-clear-hotel-button');
      await tapKey('request-plan-button');
      expect(planning.overrides.last, isEmpty);
      expect(management.trips.single.outdoorBias, -1.0);
      await tester.pumpWidget(const SizedBox.shrink());
      reopened.dispose();
    },
  );

  testWidgets('shows the phone frame and honest demo planning state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      DavelTraceApp(repository: FakeManagementRepository(seeded: true)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MainShell), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-trip-trip-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-planning-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('source-status-banner')), findsOneWidget);
    expect(find.byKey(const Key('request-plan-button')), findsNothing);
    expect(
      find.byKey(const Key('preview-plan-seeded-balanced')),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map-tab')), findsOneWidget);
    expect(find.byKey(const Key('expenses-tab')), findsOneWidget);
    expect(find.byKey(const Key('profile-tab')), findsOneWidget);
  });

  test('retries reuse stable lifecycle keys', () async {
    final planning = _LifecyclePlanningRepository();
    final state = AppState(
      FakeManagementRepository(seeded: true),
      planningRepository: planning,
    );
    await state.initialize();

    await state.requestPlan();
    await state.requestPlan();
    await state.acceptAlternative(_LifecyclePlanningRepository.alternative);
    await state.acceptAlternative(_LifecyclePlanningRepository.alternative);
    await state.requestReplan();
    await state.requestReplan();

    expect(planning.planningKeys.toSet(), hasLength(1));
    expect(planning.acceptanceKeys.toSet(), hasLength(1));
    expect(planning.replanKeys.toSet(), hasLength(1));
    expect(state.currentPlanningRequestId, 'replan-request-010');
  });

  test('replan retries reuse the key only for the same inputs', () async {
    final planning = _LifecyclePlanningRepository();
    final state = AppState(_HotelManagement(), planningRepository: planning);
    addTearDown(state.dispose);
    await state.initialize();
    const from = '2026-10-18T10:30:00+07:00';
    const fix = {'lat': 16.05, 'lon': 108.2, 'accuracy_m': 9.0};

    await state.requestReplan(remainingFrom: from, currentLocation: fix);
    await state.requestReplan(
      remainingFrom: from,
      currentLocation: {'accuracy_m': 9, 'lon': 108.2, 'lat': 16.05},
    );
    await state.requestReplan(
      remainingFrom: from,
      currentLocation: {'lat': 16.06, 'lon': 108.2},
    );
    await state.requestReplan(remainingFrom: from, currentLocation: fix);
    await state.retryWithMustVisits(['bridge']);

    expect(planning.replanKeys[1], planning.replanKeys[0]);
    expect(planning.replanKeys.skip(1).toSet(), hasLength(4));
    expect(planning.replanInputs.last, containsPair('current_location', fix));
    expect(planning.replanInputs.last, containsPair('remaining_from', from));
    expect(planning.replanInputs.last['changed_constraints'], {
      'must_visit_override': ['bridge'],
    });
    expect(planning.planningKeys, isEmpty);
  });

  test('keeping a warned place retains the confirmed plan overrides', () async {
    final planning = _LifecyclePlanningRepository();
    final state = AppState(_HotelManagement(), planningRepository: planning);
    addTearDown(state.dispose);
    await state.initialize();
    state.aiProposal = AiInterpretationProposal.fromJson({
      'proposal_id': 'proposal-1',
    });

    await state.confirmAiProposalAndPlan(
      corrections: {
        'must_visit': ['bridge', 'museum'],
        'areas': ['trung_tam'],
      },
    );
    await state.retryWithMustVisits(['bridge']);
    await state.retryWithMustVisits(['museum']);

    expect(planning.overrides.last, {
      'must_visit': ['bridge', 'museum'],
      'areas': ['trung_tam'],
      'must_visit_override': ['bridge', 'museum'],
    });
    expect(planning.planningKeys.toSet(), hasLength(3));
  });

  testWidgets('demo route preview fits a 390x844 viewport', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      DavelTraceApp(repository: FakeManagementRepository(seeded: true)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open-trip-trip-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-planning-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('request-plan-button')), findsNothing);
    expect(
      find.byKey(const Key('preview-plan-seeded-balanced')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'accepting a Day-2 personal replan selects Day 2 and renders saved plan metadata',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final management = _HotelManagement();
      final trip = management.trips.single;
      final day2 = trip.startDate.add(const Duration(days: 1));
      final savedDay2 = SavedItineraryPlan.fromJson({
        'version_id': 'version-010',
        'trip_id': trip.id,
        'request': {
          'trip': {'start_date': isoDate(trip.startDate)},
        },
        'plan': {
          'profile': 'balanced',
          'total_cost': 420000,
          'total_km': 12.5,
          'total_minutes': 240,
          'passed': true,
          'window': {'day': 2, 'date': isoDate(day2), 'start_time': '13:00'},
          'gps_origin': {
            'used': true,
            'anchor_name': 'Cầu Rồng',
            'anchor_m': 120,
          },
          'access_fees': [
            {'name': 'Vé Sun World', 'vnd': 320000, 'day': 1},
          ],
          'segments': [
            {
              'transfers': [
                {
                  'mode': 'cable_car',
                  'name': 'Bà Nà',
                  'runs': '08:00-16:30',
                  'minutes': 20,
                },
              ],
            },
          ],
          'warnings': ['Chú ý giờ cáp treo cuối ngày.'],
          'activities': [
            {
              'poi_id': 'hotel-1',
              'name': 'Cầu Rồng',
              'day': 1,
              'start': '13:30',
            },
          ],
        },
      });
      final planning = _LifecyclePlanningRepository()
        ..savedPlan = savedDay2
        ..response = savedDay2.plan;
      final state = AppState(management, planningRepository: planning);
      addTearDown(state.dispose);
      await state.initialize();
      state.selectTripDate(trip.startDate);
      await state.requestReplan(
        remainingFrom: '${isoDate(day2)}T13:00:00+07:00',
      );
      await state.acceptAlternative(state.planAlternatives.single);

      expect(DateUtils.isSameDay(state.selectedTripDate, day2), isTrue);
      expect(state.savedPlanForSelectedDay, isNotNull);
      expect(state.savedPlanForSelectedDay!.plan.activities, hasLength(1));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ItineraryScreen(state: state, onOpenMap: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('saved-plan-metadata')), findsOneWidget);
      expect(find.text('Cầu Rồng'), findsOneWidget);
      expect(find.textContaining('Lập tiếp từ Ngày 2'), findsOneWidget);
      expect(
        find.textContaining('Xuất phát từ vị trí GPS gần Cầu Rồng'),
        findsOneWidget,
      );
      expect(find.textContaining('Vé Sun World · Ngày 2 ·'), findsOneWidget);
      expect(find.textContaining('Cáp treo · Bà Nà · 20 phút'), findsOneWidget);
      expect(find.text('Chú ý giờ cáp treo cuối ngày.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('PlaceNameCandidate description translates raw type to Vietnamese', () {
    const candidate = PlaceNameCandidate(
      id: 'beach-1',
      name: 'Bãi biển Mỹ Khê',
      type: 'beach',
      address: 'Sơn Trà',
    );
    expect(candidate.description, 'Bãi biển · Sơn Trà');
  });

  testWidgets('PersonalReplanEditor disables time picker while locating GPS', (
    tester,
  ) async {
    final pendingLocation = Completer<MapLocationResult>();
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    final today = DateUtils.dateOnly(now);
    final trip = Trip.fromJson({
      ...FakeManagementRepository(seeded: true).trips.single.toJson(),
      'start_date': isoDate(today),
      'end_date': isoDate(today.add(const Duration(days: 1))),
    });
    final provider = _PendingLocationProvider(pendingLocation.future);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PersonalReplanEditor(trip: trip, locationProvider: provider),
        ),
      ),
    );
    await tester.pumpAndSettle();

    TextButton timeButton() => tester.widget<TextButton>(
      find.ancestor(
        of: find.byIcon(Icons.schedule_outlined),
        matching: find.byType(TextButton),
      ),
    );

    expect(timeButton().onPressed, isNotNull);
    await tester.tap(find.text('Dùng vị trí hiện tại'));
    await tester.pump();
    expect(timeButton().onPressed, isNull);

    pendingLocation.complete(
      const MapLocationResult(
        MapLocationStatus.located,
        location: MapLocation(latitude: 16.06, longitude: 108.22),
      ),
    );
    await tester.pumpAndSettle();
    expect(timeButton().onPressed, isNotNull);
  });
}

class _PendingLocationProvider implements MapLocationProvider {
  const _PendingLocationProvider(this._future);

  final Future<MapLocationResult> _future;

  @override
  Future<MapLocationResult> currentLocation() => _future;

  @override
  Stream<MapLocationResult> watchLocation() => const Stream.empty();
}
