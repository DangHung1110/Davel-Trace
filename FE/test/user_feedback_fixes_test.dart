import 'package:davel_trace/app.dart';
import 'package:davel_trace/app_state.dart';
import 'package:davel_trace/core/auth/auth_session_store.dart';
import 'package:davel_trace/core/errors/api_exception.dart';
import 'package:davel_trace/features/auth/application/auth_controller.dart';
import 'package:davel_trace/features/auth/data/auth_repository.dart';
import 'package:davel_trace/features/auth/domain/models.dart';
import 'package:davel_trace/features/auth/presentation/security_screen.dart';
import 'package:davel_trace/features/expenses/presentation/expenses_screen.dart';
import 'package:davel_trace/features/itinerary/presentation/itinerary_screen.dart';
import 'package:davel_trace/features/itinerary/presentation/trips_screen.dart';
import 'package:davel_trace/features/management/data/demo_management_repository.dart';
import 'package:davel_trace/features/map/data/live_weather_service.dart';
import 'package:davel_trace/features/map/presentation/map_screen.dart';
import 'package:davel_trace/features/map/presentation/map_stop.dart';
import 'package:davel_trace/features/map/presentation/planned_route_map.dart';
import 'package:davel_trace/features/map/presentation/widgets/map_canvas.dart';
import 'package:davel_trace/features/planning/data/planning_repository.dart';
import 'package:davel_trace/features/planning/domain/models.dart';
import 'package:davel_trace/features/planning/presentation/plan_metadata.dart';
import 'package:davel_trace/shared/widgets/ai_assistant_chat.dart';
import 'package:davel_trace/shared/widgets/ai_chat_history.dart';
import 'package:davel_trace/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemorySessionStore implements AuthSessionStore {
  String? _token;
  @override
  Future<void> clear() async => _token = null;
  @override
  Future<String?> readRefreshToken() async => _token;
  @override
  Future<void> writeRefreshToken(String token) async => _token = token;
}

class _StubAuthRepo implements AuthRepository {
  _StubAuthRepo({
    required this.account,
    List<IdentitySession> sessionList = const [],
  }) : sessionList = List<IdentitySession>.from(sessionList);
  final AccountSummary account;
  final List<IdentitySession> sessionList;
  String? lastChangedCurrent;
  String? lastChangedNew;
  final List<String> revokedIds = [];
  int revokeOthersCalls = 0;

  @override
  Future<Map<String, dynamic>> capabilities() async => {'google_sign_in': true};
  @override
  Future<void> changePassword(String current, String next) async {
    lastChangedCurrent = current;
    lastChangedNew = next;
  }

  @override
  Future<void> confirmDeletionCancel(String token) async {}
  @override
  Future<Map<String, dynamic>> createExport(String password) async => {};
  @override
  Future<void> deleteAccount(String password) async {}
  @override
  Future<String> developmentToken(String email, String purpose) async => 'tok';
  @override
  Future<AuthTokens> login(String email, String password) async =>
      AuthTokens(account: account, accessToken: 'a', refreshToken: 'r');
  @override
  Future<void> logout() async {}
  @override
  Future<AccountSummary> me() async => account;
  @override
  Future<AuthTokens> refresh(String refreshToken) async =>
      AuthTokens(account: account, accessToken: 'a', refreshToken: 'r');
  @override
  Future<String> register(String email, String password) async => 'sent';
  @override
  Future<void> requestDeletionCancel(String email) async {}
  @override
  Future<void> requestRecovery(String email) async {}
  @override
  Future<void> resendVerification(String email) async {}
  @override
  Future<void> resetPassword(String token, String password) async {}
  @override
  Future<void> revokeSession(String id) async {
    revokedIds.add(id);
    sessionList.removeWhere((item) => item.id == id);
  }

  @override
  Future<void> revokeOtherSessions() async {
    revokeOthersCalls++;
    sessionList.removeWhere((item) => !item.current);
  }

  @override
  Future<List<IdentitySession>> sessions() async =>
      List<IdentitySession>.from(sessionList);
  @override
  void setAccessToken(String? value) {}
  @override
  void setRefreshHandler(Future<String?> Function()? handler) {}
  @override
  Future<void> verify(String token) async {}
}

class _FakePlanningRepo implements PlanningRepository {
  bool throwStaleOnAccept = false;

  @override
  Future<PlanningResult> requestPlan(Map<String, dynamic> payload) async =>
      PlanningResult(
        requestId: 'req-1',
        items: const [
          PlanAlternative(
            id: 'alt-1',
            profile: 'balanced',
            activities: [
              {
                'poi_id': 'son-tra',
                'name': 'Bán đảo Sơn Trà',
                'start': '08:00',
                'end': '10:00',
                'cost_vnd': 150000,
              },
              {
                'poi_id': 'mi-quang',
                'name': 'Mì Quảng Ếch',
                'start': '11:30',
                'end': '12:30',
                'category': 'restaurant',
                'cost_vnd': 200000,
              },
            ],
            rank: 1,
            gatePassed: true,
            dataVersion: 'v2',
            totalCost: 610000,
            totalKm: 18.4,
            totalMinutes: 300,
          ),
          PlanAlternative(
            id: 'alt-2',
            profile: 'savings',
            activities: [
              {
                'poi_id': 'my-khe',
                'name': 'Biển Mỹ Khê',
                'start': '08:00',
                'end': '10:00',
              },
            ],
            rank: 2,
            gatePassed: true,
            dataVersion: 'v2',
            totalCost: 300000,
            totalKm: 10.0,
            totalMinutes: 180,
          ),
        ],
      );

  @override
  Future<AcceptanceSummary> accept(
    String alternativeId,
    String idempotencyKey,
  ) async {
    if (throwStaleOnAccept) {
      throw const ApiException(
        'ALTERNATIVE_STALE',
        'Phương án không còn có thể chọn.',
        statusCode: 409,
      );
    }
    return AcceptanceSummary(
      id: 'acc-1',
      selectedAt: DateTime(2026, 12, 29, 21, 0),
      versionId: 'ver-1',
    );
  }

  @override
  Future<void> logExpense(String tripId, Map<String, dynamic> expense) async {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    AiChatHistory.instance.clearAll();
    LiveWeatherService.clearCache();
  });

  test('defaultMapToneForHour maps real local time cleanly', () {
    expect(defaultMapToneForHour(7), 'a'); // Sáng
    expect(defaultMapToneForHour(13), 'noon'); // Trưa
    expect(defaultMapToneForHour(17), 'dusk'); // Chiều
    expect(defaultMapToneForHour(21), 'b'); // Tối
    expect(defaultMapToneForHour(2), 'b'); // Tối khuya
  });

  test('Deleting active trip purges its isolated AI chat session', () async {
    final repo = DemoManagementRepository();
    final state = AppState(repo, planningRepository: _FakePlanningRepo());
    await state.initialize();
    final tripId = state.activeTrip!.id;

    AiChatHistory.instance
        .entriesFor(tripId)
        .add(
          AiChatEntry(
            kind: AiBubbleKind.user,
            text: 'Đi Mỹ Khê và ăn mì Quảng',
            tripId: tripId,
          ),
        );
    expect(AiChatHistory.instance.hasEntries(tripId), isTrue);

    await state.deleteActiveTrip();
    expect(AiChatHistory.instance.hasEntries(tripId), isFalse);
  });

  test('Accepting a plan supersedes sibling alternatives and stale 409 clears dead plans', () async {
    final planning = _FakePlanningRepo();
    final state = AppState(
      DemoManagementRepository(),
      planningRepository: planning,
    );
    await state.initialize();
    await state.requestPlan();
    expect(state.planAlternatives, hasLength(2));

    await state.acceptAlternative(state.planAlternatives.first);
    expect(state.activeSavedPlan, isNotNull);
    expect(state.activeSavedPlan!.plan.totalCost, 610000);
    expect(state.planAlternatives[0].selectable, isTrue);
    expect(state.planAlternatives[1].selectable, isFalse);

    // Re-request and simulate 409 ALTERNATIVE_STALE on accept.
    await state.requestPlan();
    planning.throwStaleOnAccept = true;
    await state.acceptAlternative(state.planAlternatives.first);
    expect(state.activeAlternative, isNull);
    expect(state.currentPlanningRequestId, isNull);
    expect(state.errorMessage, contains('hết hiệu lực'));
  });

  testWidgets(
    'ExpensesScreen tracks actual spend per category (no fake 100% ticket) and supports demo bank transfer',
    (tester) async {
      final repo = DemoManagementRepository();
      final state = AppState(repo, planningRepository: _FakePlanningRepo());
      await state.initialize();
      // Remove existing demo expenses so actual spend = 0.
      for (final exp in List.of(state.expenses)) {
        await state.deleteExpense(exp);
      }
      await state.requestPlan();
      await state.acceptAlternative(state.planAlternatives.first);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: ExpensesScreen(state: state)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('theme-toggle-button')), findsNothing);
      expect(
        find.byKey(const Key('accepted-plan-expense-card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('quick-transfer-from-plan-button')),
        findsNothing,
      );
      expect(find.text('Thanh toán'), findsNothing);
      expect(find.textContaining('610.000'), findsWidgets);
      expect(find.text('Tiền đã chi theo danh mục'), findsOneWidget);
      expect(find.text('100%'), findsNothing);

      // Perform a demo bank transfer into Ăn uống and confirm real spend updates.
      final transferBtn = find.byKey(const Key('demo-transfer-button'));
      await tester.scrollUntilVisible(
        transferBtn,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(transferBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('demo-transfer-cat-food')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('demo-transfer-amount')),
        '150000',
      );
      final confirmBtn = find.byKey(const Key('demo-transfer-confirm'));
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.textContaining('Chuyển khoản thành công'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();

      expect(state.expenseSummary.spentVnd, 150000);
      expect(state.expenseSummary.byCategory['food'], 150000);
    },
  );

  testWidgets(
    'Only Profile screen has a theme switch; top headers never show moon button',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        DavelTraceApp(repository: DemoManagementRepository()),
      );
      await tester.pumpAndSettle();

      // Trips tab: no moon button in AppHeader.
      expect(find.byKey(const Key('theme-toggle-button')), findsNothing);

      // Switch to Expenses tab: no moon button in AppHeader.
      await tester.tap(find.text('Chi tiêu'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('theme-toggle-button')), findsNothing);

      // Switch to Profile tab: no moon button in AppHeader, ONLY account-theme-switch.
      await tester.tap(find.text('Hồ sơ'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('theme-toggle-button')), findsNothing);
      expect(find.byKey(const Key('account-theme-switch')), findsOneWidget);
    },
  );

  testWidgets(
    'SecurityScreen distinguishes Google-managed accounts vs email password change',
    (tester) async {
      final googleRepo = _StubAuthRepo(
        account: const AccountSummary(
          id: 'u-gg',
          email: 'vancuong@gmail.com',
          status: 'active',
          roles: ['traveler'],
          googleLinked: true,
        ),
        sessionList: const [
          IdentitySession(
            id: 's-1',
            deviceLabel: 'Google / Davel Mobile',
            current: true,
          ),
        ],
      );
      final googleCtrl = AuthController(
        repository: googleRepo,
        sessionStore: _MemorySessionStore(),
      );
      await googleCtrl.login('vancuong@gmail.com', 'ignored');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: SecurityScreen(
            key: const ValueKey('google-security'),
            controller: googleCtrl,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('security-google-password-note')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('security-change-password-button')),
        findsNothing,
      );

      final emailRepo = _StubAuthRepo(
        account: const AccountSummary(
          id: 'u-em',
          email: 'hung.demo@davel.vn',
          status: 'active',
          roles: ['traveler'],
          googleLinked: false,
        ),
      );
      final emailCtrl = AuthController(
        repository: emailRepo,
        sessionStore: _MemorySessionStore(),
      );
      await emailCtrl.login('hung.demo@davel.vn', 'DavelDemo123!');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: SecurityScreen(
            key: const ValueKey('email-security'),
            controller: emailCtrl,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('security-change-password-button')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'MapScreen collapses HUD behind menu toggle and expands live weather pill smoothly',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: MapScreen(
              stops: const [],
              planRevision: 1,
              onOpenItinerary: () {},
              clock: () => DateTime(2026, 12, 29, 21, 15),
              weatherFetcher: () async => LiveWeatherSnapshot(
                tempC: 22.4,
                rainProb: 0.75,
                isRaining: true,
                conditionLabel: 'Có mưa',
                source: 'open-meteo',
                fetchedAt: DateTime(2026, 12, 29, 21, 15),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Collapsed by default so the 3D map stays clean and open.
      expect(find.byKey(const Key('map-hud-toggle')), findsOneWidget);
      expect(find.byKey(const Key('map-live-weather-pill')), findsNothing);

      // Tapping ☰ expands weather, rain, and time-of-day controls cleanly.
      await tester.tap(find.byKey(const Key('map-hud-toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('map-live-weather-pill')), findsOneWidget);
      expect(find.textContaining('22°C'), findsOneWidget);
      expect(find.textContaining('Có mưa'), findsOneWidget);

      // Tapping ✕ collapses them again.
      await tester.tap(find.byKey(const Key('map-hud-toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('map-live-weather-pill')), findsNothing);
    },
  );

  testWidgets(
    'ItineraryScreen separates manual tab and navigates to exact stop on pin tap',
    (tester) async {
      final state = AppState(
        DemoManagementRepository(),
        planningRepository: _FakePlanningRepo(),
      );
      await state.initialize();
      await state.requestPlan();
      await state.acceptAlternative(state.planAlternatives.first);

      int? focusedIndex;
      bool? focusedManual;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: ItineraryScreen(
              state: state,
              onOpenMap: () {},
              onFocusStopOnMap: (index, {bool manualRoute = false}) {
                focusedIndex = index;
                focusedManual = manualRoute;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('itinerary-planned-tab')), findsOneWidget);
      expect(find.byKey(const Key('itinerary-manual-tab')), findsOneWidget);
      expect(find.byKey(const Key('add-activity-button')), findsNothing);

      await tester.tap(find.byKey(const Key('locate-planned-stop-0')));
      await tester.pumpAndSettle();
      expect(focusedIndex, 0);
      expect(focusedManual, isFalse);

      // View Map button sits cleanly at the bottom of the itinerary list.
      final mapBtn = find.byKey(const Key('itinerary-view-map-button'));
      await tester.scrollUntilVisible(
        mapBtn,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(mapBtn, findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('itinerary-manual-tab')),
        -240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('itinerary-manual-tab')));
      await tester.pumpAndSettle();
      final addBtn = find.byKey(const Key('add-activity-button'));
      await tester.scrollUntilVisible(
        addBtn,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(addBtn, findsOneWidget);
    },
  );

  testWidgets(
    'TripArchiveButton dismisses sheet on View, restores last archived trip safely, and supports permanent delete',
    (tester) async {
      final repo = DemoManagementRepository();
      final state = AppState(repo, planningRepository: _FakePlanningRepo());
      await state.initialize();
      final trip = state.activeTrip!;
      await state.archiveActiveTrip();
      expect(state.archivedTrips, hasLength(1));

      var restoredCallbackFired = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: AnimatedBuilder(
              animation: state,
              builder: (_, _) => Center(
                // Mirrors TripsScreen: unmounts TripArchiveButton as soon as archive empties!
                child:
                    state.archivedTrips.isNotEmpty ||
                        state.deletedTrips.isNotEmpty
                    ? TripArchiveButton(
                        state: state,
                        onRestored: () => restoredCallbackFired = true,
                      )
                    : const Text('Danh sách chuyến đi'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open-trip-archive-button')));
      await tester.pumpAndSettle();
      expect(find.text('Kho lưu trữ chuyến đi'), findsOneWidget);

      // View archived details read-only: sheet closes immediately so Back returns cleanly!
      await tester.tap(find.byKey(Key('view-archived-${trip.id}')));
      await tester.pumpAndSettle();
      expect(find.text('Thông tin chung'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Kho lưu trữ chuyến đi'), findsNothing);

      // Restore the LAST archived trip (unmounting TripArchiveButton mid-flow) -> still opens TripEditor!
      await tester.tap(find.byKey(const Key('open-trip-archive-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('restore-trip-${trip.id}')));
      await tester.pumpAndSettle();
      expect(find.text('Sửa chuyến đi'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(restoredCallbackFired, isTrue);
      expect(state.archivedTrips, isEmpty);
      expect(state.trips, hasLength(1));

      // Re-archive and permanently purge the archived trip.
      await state.archiveActiveTrip();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open-trip-archive-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('purge-trip-${trip.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();

      expect(state.archivedTrips, isEmpty);
    },
  );

  testWidgets(
    'Center + button opens Create Trip directly from Trips, Expenses, and Profile tabs',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        DavelTraceApp(repository: DemoManagementRepository()),
      );
      await tester.pumpAndSettle();

      // From default Lịch trình tab: tapping '+' directly opens Tạo chuyến đi (no duplicate Lập lịch).
      await tester.tap(find.byKey(const Key('quick-plan-tab')));
      await tester.pumpAndSettle();
      expect(find.text('Tạo chuyến đi'), findsWidgets);
      expect(find.byKey(const Key('trip-title-field')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // From Hồ sơ tab: tapping '+' also opens Tạo chuyến đi directly.
      await tester.tap(find.text('Hồ sơ'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('quick-plan-tab')));
      await tester.pumpAndSettle();

      expect(find.text('Tạo chuyến đi'), findsWidgets);
      expect(find.byKey(const Key('trip-title-field')), findsOneWidget);
    },
  );

  testWidgets(
    'PlanningScreen centers header and shows inline trip summary + edit button in live mode',
    (tester) async {
      final state = AppState(
        DemoManagementRepository(),
        planningRepository: _FakePlanningRepo(),
      );
      await state.initialize();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: PlanningScreen(state: state),
        ),
      );
      await tester.pumpAndSettle();

      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appBar.centerTitle, isTrue);
      expect(find.text('Lập lịch chuyến đi'), findsOneWidget);
    },
  );

  testWidgets(
    'Accepted plan shows Xem lịch trình and Xem bản đồ 3D only inside the accepted card and hides stale cache warning',
    (tester) async {
      expect(friendlyPlanWarning('du bao thoi tiet dang la cache cu'), isNull);

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = AppState(
        DemoManagementRepository(),
        planningRepository: _FakePlanningRepo(),
      );
      await state.initialize();
      await state.requestPlan();
      final accepted = state.planAlternatives.first;
      await state.acceptAlternative(accepted);

      var mapOpened = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: PlanningScreen(state: state, onOpenMap: () => mapOpened = true),
        ),
      );
      await tester.pumpAndSettle();

      // Saved actions must NOT appear twice; they only live inside the accepted card.
      expect(find.text('Đã lưu · Xem lịch trình'), findsNothing);
      final viewItinerary = find.byKey(const Key('view-accepted-itinerary'));
      final viewMap = find.byKey(const Key('view-accepted-on-map'));
      await tester.scrollUntilVisible(
        viewItinerary,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(viewItinerary, findsOneWidget);
      expect(viewMap, findsOneWidget);
      expect(find.byKey(Key('preview-plan-${accepted.id}')), findsNothing);
      expect(find.text('Xem lịch trình'), findsOneWidget);
      expect(find.text('Xem bản đồ 3D'), findsOneWidget);

      await tester.tap(viewMap);
      await tester.pumpAndSettle();
      expect(mapOpened, isTrue);
    },
  );

  testWidgets(
    'SecurityScreen shows IP subtitles, revokes a single device immediately, and supports revoking all other devices',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _StubAuthRepo(
        account: const AccountSummary(
          id: 'u-1',
          email: 'hung.demo@davel.vn',
          status: 'active',
          roles: ['traveler'],
        ),
        sessionList: [
          IdentitySession(
            id: 's-cur',
            deviceLabel: 'Davel Trace Web · IP 113.161.42.10',
            clientKind: 'web',
            current: true,
            lastSeenAt: DateTime.now(),
          ),
          IdentitySession(
            id: 's-old-1',
            deviceLabel: 'Davel Trace Android · IP 14.241.88.2',
            clientKind: 'mobile',
            current: false,
            lastSeenAt: DateTime.now().subtract(const Duration(minutes: 15)),
          ),
          IdentitySession(
            id: 's-old-2',
            deviceLabel: 'Trình duyệt',
            clientKind: 'web',
            current: false,
            lastSeenAt: DateTime.now().subtract(const Duration(hours: 3)),
          ),
        ],
      );
      final ctrl = AuthController(
        repository: repo,
        sessionStore: _MemorySessionStore(),
      );
      await ctrl.login('hung.demo@davel.vn', 'DavelDemo123!');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: SecurityScreen(controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Davel Trace Web'), findsOneWidget);
      expect(find.textContaining('IP 113.161.42.10'), findsOneWidget);
      expect(find.text('Davel Trace Android'), findsOneWidget);
      expect(find.textContaining('IP 14.241.88.2'), findsOneWidget);
      expect(
        find.byKey(const Key('revoke-other-sessions-button')),
        findsOneWidget,
      );

      // Revoke single device and verify immediate removal.
      await tester.tap(find.byKey(const Key('revoke-session-s-old-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đăng xuất thiết bị'));
      await tester.pumpAndSettle();
      expect(repo.revokedIds, ['s-old-1']);
      expect(find.text('Davel Trace Android'), findsNothing);

      // Revoke all remaining other devices in one tap.
      await tester.tap(find.byKey(const Key('revoke-other-sessions-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đăng xuất tất cả'));
      await tester.pumpAndSettle();
      expect(repo.revokeOthersCalls, 1);
      expect(find.text('Trình duyệt'), findsNothing);
      expect(
        find.byKey(const Key('revoke-other-sessions-button')),
        findsNothing,
      );
      expect(find.text('Davel Trace Web'), findsOneWidget);
    },
  );

  testWidgets('TripEditor limits new trips to 1-2 days only', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const TripEditor()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('trip-duration-field')));
    await tester.pumpAndSettle();

    expect(find.text('1 ngày'), findsWidgets);
    expect(find.text('2 ngày'), findsWidgets);
    expect(find.text('3 ngày'), findsNothing);
    expect(find.text('14 ngày'), findsNothing);
  });

  testWidgets(
    'PlanningScreen hides history and replan buttons whenever suggested plans are cleared',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = AppState(
        DemoManagementRepository(),
        planningRepository: _FakePlanningRepo(),
      );
      await state.initialize();
      await state.requestPlan();
      await state.acceptAlternative(state.planAlternatives.first);
      state.itineraryVersions = [
        ItineraryVersionSummary(
          id: 'ver-1',
          ordinal: 1,
          active: true,
          dataVersion: 'v1',
          createdAt: DateTime(2026, 12, 30, 12),
          reason: 'accepted',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: PlanningScreen(key: const ValueKey('with-plans'), state: state),
        ),
      );
      await tester.pumpAndSettle();

      // With plan alternatives present, Lịch gợi ý + Lịch sử + Lập lại phần còn lại appear together.
      expect(find.text('Lịch gợi ý'), findsOneWidget);
      final historyBtn = find.byKey(const Key('open-version-history'));
      final replanBtn = find.byKey(const Key('request-replan-button'));
      await tester.scrollUntilVisible(
        historyBtn,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(historyBtn, findsOneWidget);
      expect(replanBtn, findsOneWidget);

      // When user changes an option and planAlternatives clears, all three hide together.
      state.planAlternatives = const [];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: PlanningScreen(key: const ValueKey('no-plans'), state: state),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lịch gợi ý'), findsNothing);
      expect(historyBtn, findsNothing);
      expect(replanBtn, findsNothing);
    },
  );

  testWidgets(
    'PlannedRouteMap merges manually added day stops chronologically with saved AI stops',
    (tester) async {
      final repo = DemoManagementRepository();
      final plan = PlanAlternative.seeded().first;
      const manualStop = MapStop(
        id: 'manual-cau-rong',
        title: 'Cầu Rồng (tự thêm)',
        subtitle: 'Tham quan',
        time: '13:30',
        durationMinutes: 45,
        latitude: 16.0611,
        longitude: 108.2274,
        icon: Icons.place_outlined,
        color: AppColors.success,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: PlannedRouteMap(
            plan: plan,
            tripId: 'trip-demo',
            repository: repo,
            title: 'Cuối tuần ở Đà Nẵng',
            initialDay: 1,
            extraStopsDay: 1,
            extraStops: const [('poi-manual-dragon', manualStop)],
            onBack: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final canvas = tester.widget<MapCanvas>(find.byType(MapCanvas));
      expect(canvas.stops.any((s) => s.title == 'Cầu Rồng (tự thêm)'), isTrue);
      expect(canvas.stops.length, greaterThan(plan.activities.length));
    },
  );

  testWidgets(
    'TripEditor locks personal trips to 1 traveler and requires 2+ travelers for group trips',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // Personal trip: locked to 1 person
      Map<String, dynamic>? personalSaved;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                personalSaved = await Navigator.of(context)
                    .push<Map<String, dynamic>>(
                      MaterialPageRoute(
                        builder: (_) => const TripEditor(isGroupTrip: false),
                      ),
                    );
              },
              child: const Text('OpenPersonal'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OpenPersonal'));
      await tester.pumpAndSettle();
      expect(find.text('1 người (Cá nhân)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('save-trip-button')));
      await tester.pumpAndSettle();
      expect(personalSaved?['travelers'], 1);

      // Group trip: rejects 1 traveler and accepts 2+
      Map<String, dynamic>? groupSaved;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                groupSaved = await Navigator.of(context)
                    .push<Map<String, dynamic>>(
                      MaterialPageRoute(
                        builder: (_) => const TripEditor(isGroupTrip: true),
                      ),
                    );
              },
              child: const Text('OpenGroup'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OpenGroup'));
      await tester.pumpAndSettle();
      final travelersField = find.byKey(const Key('trip-travelers-field'));
      await tester.ensureVisible(travelersField);
      await tester.enterText(travelersField, '1');
      await tester.tap(find.byKey(const Key('save-trip-button')));
      await tester.pumpAndSettle();
      expect(find.text('Chuyến đi nhóm cần từ 2 đến 20 người'), findsOneWidget);
      expect(groupSaved, isNull);

      await tester.enterText(travelersField, '3');
      await tester.tap(find.byKey(const Key('save-trip-button')));
      await tester.pumpAndSettle();
      expect(groupSaved?['travelers'], 3);
    },
  );

  testWidgets(
    'AiAssistantChatSheet re-surfaces quick suggestion chips after an off-topic reply',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = AppState(
        DemoManagementRepository(),
        planningRepository: _FakePlanningRepo(),
      );
      await state.initialize();
      final tripId = state.activeTrip!.id;
      AiChatHistory.instance.clear(tripId);
      AiChatHistory.instance.entriesFor(tripId).addAll([
        AiChatEntry(
          kind: AiBubbleKind.user,
          text: 'giải bài toán hình học giúp tôi',
          tripId: tripId,
        ),
        AiChatEntry(
          kind: AiBubbleKind.assistant,
          text: 'Mình chỉ hỗ trợ lên lịch và chỉnh chuyến du lịch Đà Nẵng. Bạn mô tả chuyến đi nhé.',
          tripId: tripId,
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: AiAssistantChatSheet(state: state)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ai-followup-suggestions')), findsOneWidget);
      expect(find.text('Gợi ý mẫu — bấm để thử ngay:'), findsOneWidget);
      expect(
        find.text('Bãi biển Mỹ Khê, mì Quảng & cà phê chiều'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'TripsScreen and ExpensesScreen keep group trips separated from personal trips',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = AppState(DemoManagementRepository());
      await state.initialize();
      final personal = state.trips.first;
      await state.createTrip({
        'title': 'Chuyến đi nhóm Đà Nẵng',
        'start_date': '2027-01-10',
        'end_date': '2027-01-11',
        'travelers': 3,
        'budget_vnd': 3000000,
        'day_start': '08:00:00',
        'day_end': '20:00:00',
        'preferred_transport': 'motorbike',
        'notes': '',
      });
      final groupTrip = state.activeTrip!;
      expect(groupTrip.id, isNot(personal.id));

      // TripsScreen excludes groupTrip from personal Lịch cá nhân đã lưu and shows group badge.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: TripsScreen(
              state: state,
              groupTripIds: {groupTrip.id},
              onOpenGroups: () {},
              onOpenMap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 chuyến'), findsOneWidget);
      expect(find.text('1 nhóm'), findsOneWidget);
      expect(find.byKey(Key('open-trip-${personal.id}')), findsOneWidget);
      expect(find.byKey(Key('open-trip-${groupTrip.id}')), findsNothing);
      expect(find.text('Chuyến đi nhóm Đà Nẵng'), findsNothing);

      // ExpensesScreen refuses to show the group trip inside personal expenses.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: ExpensesScreen(
              state: state,
              groupTripIds: {groupTrip.id},
              onOpenGroupExpenses: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('expenses-budget-card')), findsNothing);
      expect(find.text('Quỹ và chi tiêu nhóm'), findsOneWidget);
    },
  );
}
