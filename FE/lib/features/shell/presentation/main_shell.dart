import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../app_state.dart';
import '../../../core/networking/api_client.dart';
import '../../../shared/widgets/ai_assistant_chat.dart';
import '../../../shared/widgets/app_alerts.dart';
import '../../../shared/widgets/mvp3_components.dart';
import '../../../theme/app_theme.dart';
import '../../auth/auth.dart';
import '../../expenses/expenses.dart';
import '../../groups/groups.dart';
import '../../itinerary/itinerary.dart';
import '../../management/management.dart';
import '../../map/map.dart';

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.state,
    this.auth,
    this.api,
    this.initialTab = 0,
    this.initialTripDetail = false,
  });
  final AppState state;
  final AuthController? auth;
  final ApiClient? api;
  final int initialTab;
  final bool initialTripDetail;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late int _selectedIndex = widget.initialTab;
  late int _tripDetailRequest = widget.initialTripDetail ? 1 : 0;
  int _tripCollectionRequest = 0;
  late final Set<int> _visited = {0, widget.initialTab};
  bool _showManualRoute = false;
  bool _aiBubbleDismissed = false;
  int? _focusedMapStopIndex;
  int _focusedMapStopTrigger = 0;
  Set<String> _groupTripIds = const {};
  bool _inGroupWorkspace = false;
  bool _syncingPersonalSelection = false;
  String? _requestedRouteKey;

  late final List<GlobalKey<NavigatorState>> _tabNavKeys = List.generate(
    4,
    (_) => GlobalKey<NavigatorState>(),
  );
  late final List<int> _tabDepth = List<int>.filled(4, 0);
  late final List<_TabStackObserver> _tabObservers = List.generate(
    4,
    (index) => _TabStackObserver(
      onDepthChanged: (depth) {
        if (!mounted || _tabDepth[index] == depth) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _tabDepth[index] != depth) {
            setState(() => _tabDepth[index] = depth);
          }
        });
      },
    ),
  );

  NavigatorState get _activeNavigator =>
      _tabNavKeys[_selectedIndex].currentState ?? Navigator.of(context);

  bool get _canPopActiveTab => _tabDepth[_selectedIndex] > 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadGroupTripIds());
    if (widget.state.repository is DemoManagementRepository &&
        Uri.base.queryParameters['demo'] == '1' &&
        Uri.base.queryParameters['tab'] == 'group') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openGroups());
      });
    }
    if (widget.initialTab == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.state.loadRoutePreview();
      });
    }
  }

  @override
  void didUpdateWidget(covariant MainShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.api != oldWidget.api || widget.state != oldWidget.state) {
      _sample?.close();
      _sample = null;
      _groupTripIds = const {};
      unawaited(_loadGroupTripIds());
    }
  }

  Future<void> _loadGroupTripIds() async {
    final api = widget.api;
    final state = widget.state;
    if (api == null) return;
    try {
      final groups = await GroupRepository(api).list();
      if (!mounted || api != widget.api || state != widget.state) return;
      setState(
        () => _groupTripIds = {
          for (final group in groups)
            if (group['trip_id'] case final String id) id,
        },
      );
      await _ensurePersonalActiveTrip();
    } catch (_) {
      // The group workspace has its own error and retry states.
    }
  }

  Future<void> _ensurePersonalActiveTrip() async {
    if (!mounted || _inGroupWorkspace || _syncingPersonalSelection) return;
    final state = widget.state;
    final active = state.activeTrip;
    if (active == null || !_groupTripIds.contains(active.id)) return;
    final personal = state.trips
        .where((trip) => !_groupTripIds.contains(trip.id))
        .firstOrNull;
    _syncingPersonalSelection = true;
    try {
      if (personal != null) {
        await state.selectTrip(personal);
      } else {
        await state.clearActiveTrip();
      }
    } catch (_) {
      // Keep UI responsive if switching active trip fails offline.
    } finally {
      _syncingPersonalSelection = false;
    }
  }

  void _select(int index, {bool manualRoute = false}) {
    final alreadySelected = _selectedIndex == index;
    if (alreadySelected) {
      _tabNavKeys[index].currentState?.popUntil((route) => route.isFirst);
    }
    setState(() {
      _selectedIndex = index;
      _visited.add(index);
      if (index == 1) {
        _showManualRoute = manualRoute;
        _requestedRouteKey = null;
      }
    });
  }

  void _openTripsCollection() {
    _tabNavKeys[0].currentState?.popUntil((route) => route.isFirst);
    _tripCollectionRequest++;
    _select(0);
  }

  void _openItineraryFromMap() {
    if (widget.state.activeTrip == null) {
      _openTripsCollection();
      return;
    }
    _tabNavKeys[0].currentState?.popUntil((route) => route.isFirst);
    _tripDetailRequest++;
    _select(0);
  }

  void _openMapAtStop(int stopIndex, {bool manualRoute = false}) {
    _tabNavKeys[1].currentState?.popUntil((route) => route.isFirst);
    setState(() {
      _selectedIndex = 1;
      _visited.add(1);
      _showManualRoute = manualRoute;
      _focusedMapStopIndex = stopIndex;
      _focusedMapStopTrigger++;
      _requestedRouteKey = null;
    });
  }

  Future<void> _openCreateTrip() async {
    final state = widget.state;
    try {
      final created = await TripsScreen.createTrip(context, state);
      if (!mounted || created == null) return;
      _tabNavKeys[0].currentState?.popUntil((route) => route.isFirst);
      _tripDetailRequest++;
      _select(0);
      showAppSuccess(context, 'Đã tạo chuyến đi "${created.title}".');
    } catch (_) {
      if (mounted) {
        showAppError(
          context,
          state.errorMessage ?? 'Không thể tạo chuyến đi. Hãy thử lại.',
        );
      }
    }
  }

  Future<void> _openQuickPlanning() async {
    final state = widget.state;
    final active = state.activeTrip;
    final activeIsGroup = active != null && _groupTripIds.contains(active.id);
    if (active == null || activeIsGroup) {
      final personalTrips = state.trips
          .where((trip) => !_groupTripIds.contains(trip.id))
          .toList();
      if (personalTrips.isNotEmpty) {
        _openTripsCollection();
        showAppInfo(
          context,
          'Chọn một chuyến cá nhân trong danh sách để lập lịch.',
        );
        return;
      }
      try {
        final created = await TripsScreen.createTrip(context, state);
        if (!mounted || created == null) return;
      } catch (_) {
        if (mounted) {
          showAppError(
            context,
            state.errorMessage ?? 'Không thể tạo chuyến đi. Hãy thử lại.',
          );
        }
        return;
      }
    }
    if (!mounted) return;
    final tripId = state.activeTrip?.id;
    final isGroupTrip = tripId != null && _groupTripIds.contains(tripId);
    // Switch to Lịch trình tab if currently on full-screen Map so bottom bar stays visible.
    if (_selectedIndex == 1) {
      _select(0);
    }
    final nav =
        _tabNavKeys[_selectedIndex].currentState ?? Navigator.of(context);
    await nav.push<void>(
      MaterialPageRoute(
        builder: (_) => PlanningScreen(
          state: state,
          groupApi: isGroupTrip ? widget.api : null,
          onOpenMap: () => _select(1),
        ),
      ),
    );
  }

  void _openAiAssistant() {
    final state = widget.state;
    final tripId = state.activeTrip?.id;
    final isGroupTrip = tripId != null && _groupTripIds.contains(tripId);
    unawaited(
      showAiAssistantChat(
        context,
        state: state,
        isGroup: isGroupTrip,
        onOpenPlanning: () {
          if (mounted) unawaited(_openQuickPlanning());
        },
        onNeedTrip: () {
          if (mounted) unawaited(TripsScreen.createTrip(context, state));
        },
      ),
    );
  }

  SampleGroupClient? _sample;
  @override
  void dispose() {
    _sample?.close();
    super.dispose();
  }

  Future<void> _openGroups({bool expenses = false}) async {
    final api = widget.api;
    if (api == null) {
      if (widget.state.repository is! DemoManagementRepository) return;
      final sample = _sample ??= SampleGroupClient(
        catalog: widget.state.repository as DemoManagementRepository,
        interests: () {
          final profile = widget.state.activeProfile;
          return [
            ...?profile?.preferredActivities,
            ...?profile?.foodPreferences,
          ];
        },
      );
      await _activeNavigator.push<void>(
        MaterialPageRoute(
          builder: (_) => GroupTripsScreen(
            api: ApiClient(client: sample, baseUrl: 'https://sample.invalid'),
            ownedTrips: const [],
            sample: true,
            openExpensesOnSelection: expenses,
            openPlanning: (_) async {},
            onSignIn: widget.auth?.status == AuthStatus.demo
                ? () {
                    Navigator.of(
                      context,
                      rootNavigator: true,
                    ).popUntil((route) => route.isFirst);
                    widget.auth?.leaveDemo();
                  }
                : null,
          ),
        ),
      );

      return;
    }
    final state = widget.state;
    _inGroupWorkspace = true;
    try {
      await _activeNavigator.push<void>(
        MaterialPageRoute(
          builder: (routeContext) => AnimatedBuilder(
            animation: state,
            builder: (context, _) => GroupTripsScreen(
              api: api,
              ownedTrips: state.trips,
              openExpensesOnSelection: expenses,
              createTrip: () =>
                  TripsScreen.createTrip(context, state, isGroup: true),
              onGroupEnabled: (id) {
                if (mounted && !_groupTripIds.contains(id)) {
                  setState(() => _groupTripIds = {..._groupTripIds, id});
                }
              },
              onTripDeleted: (id) async {
                if (mounted) {
                  setState(() {
                    _groupTripIds = {..._groupTripIds}..remove(id);
                  });
                }
                if (mounted &&
                    identical(state, widget.state) &&
                    widget.auth?.status == AuthStatus.authenticated) {
                  await state.refresh();
                }
              },
              editTrip: (id) async {
                try {
                  final (trip, _, _) = await state.repository.getTrip(id);
                  if (!routeContext.mounted) return;
                  await state.selectTrip(trip);
                  if (!routeContext.mounted || state.activeTrip?.id != id) {
                    return;
                  }
                  await ItineraryScreen(
                    state: state,
                    groupApi: api,
                    onOpenMap: () => _select(1),
                  ).openTripEditor(routeContext, trip: state.activeTrip!);
                } catch (_) {
                  if (routeContext.mounted) {
                    showAppError(
                      routeContext,
                      state.errorMessage ?? 'Không thể mở thông tin chuyến đi.',
                    );
                  }
                }
              },
              openPlanning: (id) async {
                try {
                  final trip =
                      state.trips.where((trip) => trip.id == id).firstOrNull ??
                      (await state.repository.getTrip(id)).$1;
                  if (!routeContext.mounted) return;
                  await state.selectTrip(trip);
                  if (!routeContext.mounted || state.activeTrip?.id != id) {
                    return;
                  }
                  await Navigator.of(routeContext).push<void>(
                    MaterialPageRoute(
                      builder: (_) =>
                          PlanningScreen(state: state, groupApi: api),
                    ),
                  );
                } catch (_) {
                  if (routeContext.mounted) {
                    showAppError(
                      routeContext,
                      state.errorMessage ?? 'Không thể mở lập lịch cho nhóm.',
                    );
                  }
                }
              },
              openReplan: (id) async {
                try {
                  final trip =
                      state.trips.where((trip) => trip.id == id).firstOrNull ??
                      (await state.repository.getTrip(id)).$1;
                  if (!routeContext.mounted) return;
                  await state.selectTrip(trip);
                  if (!routeContext.mounted || state.activeTrip?.id != id) {
                    return;
                  }
                  await Navigator.of(routeContext).push<void>(
                    MaterialPageRoute(
                      builder: (_) => GroupReplanScreen(
                        state: state,
                        api: api,
                        trip: state.activeTrip!,
                      ),
                    ),
                  );
                } catch (_) {
                  if (routeContext.mounted) {
                    showAppError(
                      routeContext,
                      state.errorMessage ?? 'Không thể mở lập lại lịch nhóm.',
                    );
                  }
                }
              },
            ),
          ),
        ),
      );
    } finally {
      _inGroupWorkspace = false;
    }
    if (mounted &&
        identical(state, widget.state) &&
        widget.auth?.status == AuthStatus.authenticated) {
      await state.refresh();
    }
    if (mounted) await _loadGroupTripIds();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) => _buildShell(context),
  );

  Widget _buildShell(BuildContext context) {
    final t = context.mvp3;
    final state = widget.state;
    final savedPlan = state.savedPlanForSelectedDay;
    final manualStopsWithPoi = <(String, MapStop)>[];
    for (final activity in state.activitiesForSelectedDay) {
      final poiId = activity.poiId;
      if (poiId == null || poiId.isEmpty) continue;
      final stop = MapStop.fromActivity(
        activity,
        place: state.mapPlaces[poiId],
      );
      if (stop.hasLocation) {
        manualStopsWithPoi.add((poiId, stop));
      }
    }
    final stops = manualStopsWithPoi.map((entry) => entry.$2).toList();
    final selectedDayIndex =
        state.activeTrip == null || state.selectedTripDate == null
        ? 1
        : (state.selectedTripDate!
                      .difference(state.activeTrip!.startDate)
                      .inDays +
                  1)
              .clamp(1, 14);
    final manualSignature = manualStopsWithPoi
        .map((entry) => '${entry.$1}:${entry.$2.time}')
        .join(',');
    if (_selectedIndex == 1 &&
        (_showManualRoute || savedPlan == null) &&
        state.routePreview == null &&
        state.activeTrip != null &&
        state.activitiesForSelectedDay.any((a) => a.poiId != null)) {
      final routeKey =
          '${state.activeTrip!.id}:${state.selectedTripDate}:${state.itinerary?.version}:${state.activitiesForSelectedDay.map((a) => a.id).join(',')}';
      if (_requestedRouteKey != routeKey) {
        _requestedRouteKey = routeKey;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && state.routePreview == null) {
            unawaited(state.loadRoutePreview());
          }
        });
      }
    } else if (state.routePreview != null) {
      _requestedRouteKey = null;
    }

    final pages = IndexedStack(
      index: _selectedIndex,
      children: [
        _TabNavigator(
          navigatorKey: _tabNavKeys[0],
          observer: _tabObservers[0],
          child: TripsScreen(
            state: state,
            onOpenGroups:
                widget.auth == null &&
                    state.repository is! DemoManagementRepository
                ? null
                : _openGroups,
            groupTripIds: _groupTripIds,
            groupApi: widget.api,
            onOpenMap: () => _select(1),
            onOpenManualMap: () => _select(1, manualRoute: true),
            onFocusStopOnMap: _openMapAtStop,
            onRefreshGroups: () => unawaited(_loadGroupTripIds()),
            detailRequest: _tripDetailRequest,
            collectionRequest: _tripCollectionRequest,
          ),
        ),
        _TabNavigator(
          navigatorKey: _tabNavKeys[1],
          observer: _tabObservers[1],
          child: _visited.contains(1) && savedPlan != null && !_showManualRoute
              ? PlannedRouteMap(
                  key: ValueKey((
                    savedPlan.versionId,
                    state.selectedTripDate,
                    manualSignature,
                  )),
                  plan: savedPlan.plan,
                  tripId: savedPlan.tripId,
                  repository: state.repository,
                  resolvePlace: (id) async =>
                      state.mapPlaces[id] ??
                      await state.repository.getPoiDetails(id),
                  title: state.activeTrip!.title,
                  initialDay: selectedDayIndex,
                  extraStops: manualStopsWithPoi,
                  extraStopsDay: selectedDayIndex,
                  isActive: _selectedIndex == 1 && _tabDepth[1] == 0,
                  hasFloatingDock: true,
                  focusStopIndex: _focusedMapStopIndex,
                  focusStopTrigger: _focusedMapStopTrigger,
                  onBack: _openItineraryFromMap,
                  onOpenTrips: _openTripsCollection,
                )
              : _visited.contains(1)
              ? MapScreen(
                  isActive: _selectedIndex == 1 && _tabDepth[1] == 0,
                  stops: stops,
                  planRevision: state.itinerary?.version ?? 0,
                  tripTitle: state.activeTrip?.title,
                  routePreview: state.routePreview,
                  focusStopIndex: _focusedMapStopIndex,
                  focusStopTrigger: _focusedMapStopTrigger,
                  onOpenItinerary: _openItineraryFromMap,
                  onOpenTrips: _openTripsCollection,
                  onRetryRoute: () => unawaited(state.loadRoutePreview()),
                )
              : const SizedBox.shrink(),
        ),
        _TabNavigator(
          navigatorKey: _tabNavKeys[2],
          observer: _tabObservers[2],
          child: ExpensesScreen(
            state: state,
            groupTripIds: _groupTripIds,
            onOpenGroupExpenses:
                widget.auth == null &&
                    state.repository is! DemoManagementRepository
                ? null
                : () => _openGroups(expenses: true),
            onOpenTrips: () {
              _tabNavKeys[0].currentState?.popUntil((route) => route.isFirst);
              _tripCollectionRequest++;
              _select(0);
            },
          ),
        ),
        _TabNavigator(
          navigatorKey: _tabNavKeys[3],
          observer: _tabObservers[3],
          child: AccountScreen(state: state, controller: widget.auth),
        ),
      ],
    );

    final statusBanners = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (state.isMutating) const LinearProgressIndicator(minHeight: 2),
        if (state.syncStatus case final sync?
            when sync.usingStaleCache ||
                sync.pendingCount > 0 ||
                sync.conflictCount > 0 ||
                sync.failedCount > 0)
          OfflineSyncBanner(state: state),
        if (state.errorMessage != null && !_canPopActiveTab)
          _StaleDataBanner(
            message: state.errorMessage!,
            onRetry: state.refresh,
            onDismiss: state.clearError,
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final isDesktop = Mvp3Breakpoints.isDesktop(maxW);
        final showThirdColumn = maxW >= 1160;

        if (isDesktop) {
          final isMap = _selectedIndex == 1;
          final mainWidth = showThirdColumn
              ? (isMap
                    ? Mvp3Spacing.desktopMapSectionWidth
                    : Mvp3Spacing.desktopSectionWidth)
              : null;
          return PopScope(
            canPop: !_canPopActiveTab,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && _canPopActiveTab) {
                _tabNavKeys[_selectedIndex].currentState?.maybePop();
              }
            },
            child: Scaffold(
              key: const Key('desktop-shell'),
              backgroundColor: t.ground,
              body: SafeArea(
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(Mvp3Spacing.desktopPadding),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _DesktopSidebar(
                            selectedIndex: _selectedIndex,
                            hasGroups:
                                widget.auth != null ||
                                state.repository is DemoManagementRepository,
                            onSelect: (index) {
                              HapticFeedback.selectionClick();
                              if (index == 0) {
                                _tabNavKeys[0].currentState?.popUntil(
                                  (route) => route.isFirst,
                                );
                                _tripCollectionRequest++;
                              }
                              _select(index);
                            },
                            onOpenPlanning: _openQuickPlanning,
                            onOpenGroups: _openGroups,
                          ),
                          const SizedBox(width: Mvp3Spacing.desktopGap),
                          if (mainWidth != null)
                            SizedBox(
                              width: mainWidth,
                              child: _DesktopPanel(
                                child: Column(
                                  children: [
                                    statusBanners,
                                    Expanded(child: pages),
                                  ],
                                ),
                              ),
                            )
                          else
                            Expanded(
                              child: _DesktopPanel(
                                child: Column(
                                  children: [
                                    statusBanners,
                                    Expanded(child: pages),
                                  ],
                                ),
                              ),
                            ),
                          if (showThirdColumn) ...[
                            const SizedBox(width: Mvp3Spacing.desktopGap),
                            Expanded(
                              child: _DesktopPanel(
                                child: _DesktopContextPane(
                                  selectedIndex: _selectedIndex,
                                  state: state,
                                  onOpenMap: () => _select(1),
                                  onOpenItinerary: _openItineraryFromMap,
                                  onOpenPlanning: _openQuickPlanning,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (!state.isDemoManagement &&
                        _selectedIndex == 0 &&
                        !_aiBubbleDismissed)
                      Positioned.fill(
                        child: AiAssistantFloatingBubble(
                          state: state,
                          bottomMargin: 24,
                          onTap: _openAiAssistant,
                          onDismiss: () =>
                              setState(() => _aiBubbleDismissed = true),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        }

        // Phone / narrow viewport (< 960px): persistent bottom navigation bar
        // stays visible across every pushed sub-screen via nested tab navigators.
        final isMapRoot = _selectedIndex == 1 && _tabDepth[1] == 0;
        final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 120;
        void handlePhoneTabTap(int index) {
          HapticFeedback.selectionClick();
          if (index == 0) {
            _tabNavKeys[0].currentState?.popUntil((route) => route.isFirst);
            _tripCollectionRequest++;
          }
          _select(index);
        }

        return PopScope(
          canPop: !_canPopActiveTab,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _canPopActiveTab) {
              _tabNavKeys[_selectedIndex].currentState?.maybePop();
            }
          },
          child: Scaffold(
            key: const Key('phone-shell'),
            backgroundColor: t.paper,
            body: SafeArea(
              child: Stack(
                children: [
                  Column(
                    children: [
                      statusBanners,
                      Expanded(child: pages),
                      if (!isMapRoot && !keyboardOpen)
                        _PhoneBottomBar(
                          selectedIndex: _selectedIndex,
                          onSelect: handlePhoneTabTap,
                          onCenterAction: _openCreateTrip,
                        ),
                    ],
                  ),
                  if (isMapRoot && !keyboardOpen)
                    Positioned(
                      left: 14,
                      right: 14,
                      bottom: 14,
                      child: PointerInterceptor(
                        child: _PhoneFloatingMapDock(
                          selectedIndex: _selectedIndex,
                          onSelect: handlePhoneTabTap,
                          onCenterAction: _openCreateTrip,
                        ),
                      ),
                    ),
                  if (!state.isDemoManagement &&
                      _selectedIndex == 0 &&
                      !_aiBubbleDismissed &&
                      !keyboardOpen &&
                      !_canPopActiveTab)
                    Positioned.fill(
                      child: AiAssistantFloatingBubble(
                        state: state,
                        bottomMargin: 80,
                        onTap: _openAiAssistant,
                        onDismiss: () =>
                            setState(() => _aiBubbleDismissed = true),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DesktopPanel extends StatelessWidget {
  const _DesktopPanel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.paper,
        borderRadius: BorderRadius.circular(Mvp3Radii.panel),
        border: Border.all(color: t.line),
        boxShadow: t.cardShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Mvp3Radii.panel),
        child: child,
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.selectedIndex,
    required this.hasGroups,
    required this.onSelect,
    required this.onOpenPlanning,
    required this.onOpenGroups,
  });

  final int selectedIndex;
  final bool hasGroups;
  final ValueChanged<int> onSelect;
  final VoidCallback onOpenPlanning;
  final VoidCallback onOpenGroups;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final themeCtrl = ThemeControllerScope.maybeOf(context);
    return SizedBox(
      width: Mvp3Spacing.desktopAsideWidth,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 36),
              child: Row(
                children: [
                  const Mvp3BrandMark(size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Davel Trace',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: t.ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.9,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _SidebarNavItem(
              key: const Key('map-tab'),
              icon: Icons.map_outlined,
              selectedIcon: Icons.map_rounded,
              label: 'Bản đồ',
              selected: selectedIndex == 1,
              onTap: () => onSelect(1),
            ),
            _SidebarNavItem(
              key: const Key('itinerary-tab'),
              icon: Icons.calendar_today_outlined,
              selectedIcon: Icons.calendar_today_rounded,
              label: 'Lịch trình',
              selected: selectedIndex == 0,
              onTap: () => onSelect(0),
            ),
            _SidebarNavItem(
              key: const Key('quick-plan-tab'),
              icon: Icons.explore_outlined,
              selectedIcon: Icons.explore_rounded,
              label: 'Lập lịch',
              selected: false,
              onTap: onOpenPlanning,
            ),
            _SidebarNavItem(
              key: const Key('expenses-tab'),
              icon: Icons.account_balance_wallet_outlined,
              selectedIcon: Icons.account_balance_wallet_rounded,
              label: 'Chi tiêu',
              selected: selectedIndex == 2,
              onTap: () => onSelect(2),
            ),
            if (hasGroups)
              _SidebarNavItem(
                key: const Key('groups-tab'),
                icon: Icons.groups_outlined,
                selectedIcon: Icons.groups_rounded,
                label: 'Nhóm',
                selected: false,
                onTap: onOpenGroups,
              ),
            _SidebarNavItem(
              key: const Key('profile-tab'),
              icon: Icons.person_outline_rounded,
              selectedIcon: Icons.person_rounded,
              label: 'Hồ sơ',
              selected: selectedIndex == 3,
              onTap: () => onSelect(3),
            ),
            const Spacer(),
            if (themeCtrl != null)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: t.paper,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: t.line),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _ThemeChip(
                        key: const Key('theme-light-button'),
                        label: 'Cát sáng',
                        icon: Icons.light_mode_rounded,
                        selected: !t.isDark,
                        onTap: () => themeCtrl.setMode(ThemeMode.light),
                      ),
                    ),
                    Expanded(
                      child: _ThemeChip(
                        key: const Key('theme-dark-button'),
                        label: 'Xanh vịnh',
                        icon: Icons.dark_mode_rounded,
                        selected: t.isDark,
                        onTap: () => themeCtrl.setMode(ThemeMode.dark),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ThemeChip extends StatelessWidget {
  const _ThemeChip({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Material(
      color: selected ? t.soft : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: selected ? t.accent : t.muted),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? t.accent : t.muted,
                    fontSize: 11.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    super.key,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected ? t.soft : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Icon(
                  selected ? selectedIcon : icon,
                  size: 20,
                  color: selected ? t.accent : t.muted,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? t.accent : t.ink,
                      fontSize: 15.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Contextual right-hand panel on Desktop.
class _DesktopContextPane extends StatelessWidget {
  const _DesktopContextPane({
    required this.selectedIndex,
    required this.state,
    required this.onOpenMap,
    required this.onOpenItinerary,
    required this.onOpenPlanning,
  });

  final int selectedIndex;
  final AppState state;
  final VoidCallback onOpenMap;
  final VoidCallback onOpenItinerary;
  final VoidCallback onOpenPlanning;

  String _formatDateRange(Trip trip) {
    final s = trip.startDate;
    final e = trip.endDate;
    final days = (e.difference(s).inDays + 1).clamp(1, 365);
    if (days == 1 && selectedIndex != 1) {
      return '${s.day} thg ${s.month}, ${s.year} · ${trip.travelers} người';
    }
    final nights = (days - 1).clamp(0, 364);
    final span = s.year == e.year && s.month == e.month
        ? '${s.day} – ${e.day} thg ${e.month}, ${e.year}'
        : s.year == e.year
        ? '${s.day} thg ${s.month} – ${e.day} thg ${e.month}, ${e.year}'
        : '${s.day}/${s.month}/${s.year} – ${e.day}/${e.month}/${e.year}';
    return '$span · $days ngày $nights đêm';
  }

  String _hhmm(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  String _transportLabel(String value) => switch (value) {
    'car' => 'Ô tô',
    'walk' => 'Đi bộ',
    'mixed' => 'Linh hoạt',
    _ => 'Xe máy',
  };

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final trip = state.activeTrip;
    final savedPlan = state.savedPlanForSelectedDay;
    final activities = state.activitiesForSelectedDay;
    final plannedStops = savedPlan?.plan.activities ?? const [];

    return ColoredBox(
      color: t.paper,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (trip != null) ...[
            Mvp3TripCoverCard(
              title: trip.title,
              subtitle: _formatDateRange(trip),
              height: Mvp3Spacing.tripCoverDesktopHeight,
              onTap: onOpenItinerary,
            ),
            const SizedBox(height: 16),
          ],
          if (selectedIndex == 2 && trip != null) ...[
            Mvp3SectionHeading(
              title: 'Ngân sách chuyến đi',
              trailingText: '${trip.travelers} người',
            ),
            Mvp3ListRow(
              icon: Icons.calendar_today_outlined,
              title:
                  trip.startDate.month == trip.endDate.month &&
                      trip.startDate.year == trip.endDate.year
                  ? '${trip.startDate.day} – ${trip.endDate.day} tháng ${trip.endDate.month}'
                  : '${trip.startDate.day}/${trip.startDate.month} – ${trip.endDate.day}/${trip.endDate.month}',
              subtitle:
                  '${(trip.endDate.difference(trip.startDate).inDays + 1).clamp(1, 365)} ngày · ${trip.dayStart.substring(0, 5)} – ${trip.dayEnd.substring(0, 5)}',
              toneIndex: 0,
            ),
            Mvp3ListRow(
              icon: Icons.groups_outlined,
              title: '${trip.travelers} người lớn',
              subtitle: 'Phương tiện: ${_transportLabel(trip.transport)}',
              toneIndex: 2,
            ),
            Mvp3ListRow(
              icon: Icons.account_balance_wallet_outlined,
              title: trip.budgetVnd > 0
                  ? moneyVnd(trip.budgetVnd)
                  : 'Chưa đặt hạn mức',
              subtitle: 'Ngân sách dự kiến',
              toneIndex: 1,
              showDivider: false,
            ),
          ] else ...[
            Mvp3SectionHeading(
              title: selectedIndex == 1
                  ? 'Lịch trình hôm nay'
                  : 'Điểm dừng trong ngày',
              trailingText:
                  '${plannedStops.isNotEmpty ? plannedStops.length : activities.length} điểm dừng',
            ),
            if (plannedStops.isEmpty && activities.isEmpty)
              Mvp3StateNotice(
                icon: Icons.explore_outlined,
                message: 'Chưa có điểm dừng cho ngày này',
                detail: 'Tạo lịch trình AI hoặc thêm điểm dừng để xem tuyến đường trên bản đồ.',
                actionLabel: 'Lập lịch AI',
                onAction: onOpenPlanning,
              )
            else if (plannedStops.isNotEmpty)
              for (var i = 0; i < plannedStops.length; i++)
                Mvp3StopRow(
                  index: i + 1,
                  timeText: plannedStops[i]['start']?.toString() ?? '',
                  title:
                      plannedStops[i]['name']?.toString() ??
                      state
                          .mapPlaces[plannedStops[i]['poi_id']?.toString()]
                          ?.name ??
                      'Điểm dừng ${i + 1}',
                  subtitle: [
                    poiTypeLabel(
                      plannedStops[i]['category']?.toString() ??
                          plannedStops[i]['type']?.toString() ??
                          '',
                    ),
                    if (plannedStops[i]['duration_min'] != null)
                      '${plannedStops[i]['duration_min']} phút',
                  ].where((s) => s.isNotEmpty).join(' · '),
                  active: i == 0,
                  showConnector: i < plannedStops.length - 1,
                  onTap: onOpenMap,
                )
            else
              for (var i = 0; i < activities.length; i++)
                Mvp3StopRow(
                  index: i + 1,
                  timeText: _hhmm(activities[i].startAt),
                  title: activities[i].title,
                  subtitle: [
                    poiTypeLabel(activities[i].category),
                    if (activities[i].endAt
                            .difference(activities[i].startAt)
                            .inMinutes >
                        0)
                      '${activities[i].endAt.difference(activities[i].startAt).inMinutes} phút',
                  ].where((s) => s.isNotEmpty).join(' · '),
                  active: i == 0,
                  showConnector: i < activities.length - 1,
                  onTap: onOpenMap,
                ),
            const SizedBox(height: 16),
            Mvp3ActionButton(
              label: selectedIndex == 1
                  ? 'Mở chi tiết lịch trình'
                  : 'Xem trên bản đồ 3D',
              icon: Icons.arrow_forward_rounded,
              outline: true,
              onPressed: selectedIndex == 1 ? onOpenItinerary : onOpenMap,
            ),
          ],
        ],
      ),
    );
  }
}

/// Phone standard 5-item bottom bar matching MVP 3 `footer` (non-map pages).
class _PhoneBottomBar extends StatelessWidget {
  const _PhoneBottomBar({
    required this.selectedIndex,
    required this.onSelect,
    required this.onCenterAction,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onCenterAction;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Container(
      key: const Key('phone-bottom-bar'),
      constraints: const BoxConstraints(
        minHeight: Mvp3Spacing.standardNavHeight,
      ),
      decoration: BoxDecoration(
        color: t.paper,
        border: Border(top: BorderSide(color: t.line)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _PhoneNavTab(
            key: const Key('map-tab'),
            icon: Icons.map_outlined,
            selectedIcon: Icons.map_rounded,
            label: 'Bản đồ',
            selected: selectedIndex == 1,
            onTap: () => onSelect(1),
          ),
          _PhoneNavTab(
            key: const Key('itinerary-tab'),
            icon: Icons.calendar_today_outlined,
            selectedIcon: Icons.calendar_today_rounded,
            label: 'Lịch trình',
            selected: selectedIndex == 0,
            onTap: () => onSelect(0),
          ),
          Tooltip(
            message: 'Tạo chuyến đi',
            child: Material(
              key: const Key('quick-plan-tab'),
              color: t.accent,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onCenterAction,
                child: SizedBox(
                  width: 50,
                  height: 50,
                  child: Icon(Icons.add_rounded, size: 26, color: t.onAccent),
                ),
              ),
            ),
          ),
          _PhoneNavTab(
            key: const Key('expenses-tab'),
            icon: Icons.account_balance_wallet_outlined,
            selectedIcon: Icons.account_balance_wallet_rounded,
            label: 'Chi tiêu',
            selected: selectedIndex == 2,
            onTap: () => onSelect(2),
          ),
          _PhoneNavTab(
            key: const Key('profile-tab'),
            icon: Icons.person_outline_rounded,
            selectedIcon: Icons.person_rounded,
            label: 'Hồ sơ',
            selected: selectedIndex == 3,
            onTap: () => onSelect(3),
          ),
        ],
      ),
    );
  }
}

class _PhoneNavTab extends StatelessWidget {
  const _PhoneNavTab({
    super.key,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final color = selected ? t.accent : t.muted;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(selected ? selectedIcon : icon, size: 22, color: color),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Phone floating MVP 3 5-item dock on Map screen (matches Image 3 bottom bar).
class _PhoneFloatingMapDock extends StatelessWidget {
  const _PhoneFloatingMapDock({
    required this.selectedIndex,
    required this.onSelect,
    required this.onCenterAction,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onCenterAction;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return SizedBox(
      height: 64,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          Container(
            height: Mvp3Spacing.mapDockHeight,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: t.paper.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(Mvp3Radii.full),
              border: Border.all(color: t.line),
              boxShadow: t.dockShadow,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _DockIcon(
                  key: const Key('map-tab'),
                  icon: Icons.map_rounded,
                  tooltip: 'Bản đồ',
                  active: selectedIndex == 1,
                  onTap: () => onSelect(1),
                ),
                _DockIcon(
                  key: const Key('itinerary-tab'),
                  icon: Icons.calendar_today_rounded,
                  tooltip: 'Lịch trình',
                  active: selectedIndex == 0,
                  onTap: () => onSelect(0),
                ),
                const SizedBox(width: 56),
                _DockIcon(
                  key: const Key('expenses-tab'),
                  icon: Icons.account_balance_wallet_outlined,
                  tooltip: 'Chi tiêu',
                  active: selectedIndex == 2,
                  onTap: () => onSelect(2),
                ),
                _DockIcon(
                  key: const Key('profile-tab'),
                  icon: Icons.person_outline_rounded,
                  tooltip: 'Hồ sơ',
                  active: selectedIndex == 3,
                  onTap: () => onSelect(3),
                ),
              ],
            ),
          ),
          Positioned(
            bottom: 8,
            child: Tooltip(
              message: 'Tạo chuyến đi',
              child: Material(
                key: const Key('quick-plan-tab'),
                color: t.accent,
                shape: const CircleBorder(),
                elevation: 4,
                shadowColor: t.accent.withValues(alpha: 0.35),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onCenterAction,
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: Icon(Icons.add_rounded, size: 26, color: t.onAccent),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DockIcon extends StatelessWidget {
  const _DockIcon({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? t.soft : Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, size: 20, color: active ? t.accent : t.muted),
          ),
        ),
      ),
    );
  }
}

class OfflineSyncBanner extends StatelessWidget {
  const OfflineSyncBanner({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final sync = state.syncStatus!;
    final hasConflict = sync.conflictCount > 0 || sync.failedCount > 0;
    final title = hasConflict
        ? '${sync.conflictCount + sync.failedCount} thay đổi cần xử lý'
        : sync.pendingCount > 0
        ? '${sync.pendingCount} thay đổi đang chờ lưu'
        : 'Đang xem bản lưu trên thiết bị';
    return Material(
      key: const Key('offline-sync-banner'),
      color: hasConflict ? t.errorSoft : t.ground,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
        child: Row(
          children: [
            Icon(
              hasConflict
                  ? Icons.sync_problem_rounded
                  : Icons.cloud_off_outlined,
              color: hasConflict ? t.error : t.accent,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.bodySmall),
            ),
            if (hasConflict)
              TextButton(
                key: const Key('discard-offline-conflicts-button'),
                onPressed: state.isMutating
                    ? null
                    : () async {
                        final discard = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Dùng bản đã lưu?'),
                            content: const Text(
                              'Các thay đổi chưa lưu cần xử lý sẽ bị bỏ.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Quay lại'),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: t.error,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Dùng bản đã lưu'),
                              ),
                            ],
                          ),
                        );
                        if (discard == true && context.mounted) {
                          try {
                            await state.discardOfflineConflicts();
                            if (context.mounted) {
                              showAppSuccess(
                                context,
                                'Đã khôi phục bản lưu mới nhất.',
                              );
                            }
                          } catch (_) {
                            if (context.mounted) {
                              showAppError(
                                context,
                                state.errorMessage ??
                                    'Chưa thể khôi phục dữ liệu. Hãy thử lại.',
                              );
                            }
                          }
                        }
                      },
                child: const Text('Xem lựa chọn'),
              )
            else
              TextButton(
                key: const Key('sync-offline-changes-button'),
                onPressed: state.isMutating
                    ? null
                    : () async {
                        try {
                          await state.synchronizeOfflineChanges();
                          if (context.mounted) {
                            final after = state.syncStatus;
                            if (state.errorMessage != null) {
                              showAppError(context, state.errorMessage!);
                            } else if (after != null &&
                                (after.conflictCount > 0 ||
                                    after.failedCount > 0)) {
                              showAppAlert(
                                context,
                                'Có thay đổi cần bạn xem lại trước khi đồng bộ.',
                                kind: AppAlertKind.warning,
                              );
                            } else if (after != null &&
                                after.pendingCount > 0) {
                              showAppError(
                                context,
                                'Chưa thể đồng bộ lúc này. Kiểm tra mạng rồi thử lại.',
                              );
                            } else {
                              showAppSuccess(
                                context,
                                'Đã đồng bộ thay đổi của bạn.',
                              );
                            }
                          }
                        } catch (_) {
                          if (context.mounted) {
                            showAppError(
                              context,
                              state.errorMessage ??
                                  'Chưa thể đồng bộ lúc này. Hãy thử lại.',
                            );
                          }
                        }
                      },
                child: const Text('Đồng bộ'),
              ),
          ],
        ),
      ),
    );
  }
}

class _StaleDataBanner extends StatelessWidget {
  const _StaleDataBanner({
    required this.message,
    required this.onRetry,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const Key('stale-data-error-banner'),
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: AppInlineAlert(
        message: message,
        kind: AppAlertKind.warning,
        actionLabel: 'Thử lại',
        actionKey: const Key('retry-stale-data-button'),
        onAction: onRetry,
        onDismiss: onDismiss,
      ),
    );
  }
}

class _TabStackObserver extends NavigatorObserver {
  _TabStackObserver({required this.onDepthChanged});

  final ValueChanged<int> onDepthChanged;
  int _depth = 0;

  void _emit() => onDepthChanged(_depth);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) {
      _depth++;
      _emit();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_depth > 0) {
      _depth--;
      _emit();
    }
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_depth > 0) {
      _depth--;
      _emit();
    }
  }
}

/// Nested Navigator per tab that keeps its root widget reactively synced with
/// MainShell state updates while allowing pushed sub-screens to sit cleanly
/// above the persistent bottom navigation bar.
class _TabNavigator extends StatefulWidget {
  const _TabNavigator({
    required this.navigatorKey,
    required this.observer,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final NavigatorObserver observer;
  final Widget child;

  @override
  State<_TabNavigator> createState() => _TabNavigatorState();
}

class _TabNavigatorState extends State<_TabNavigator> {
  late final ValueNotifier<Widget> _root = ValueNotifier<Widget>(widget.child);

  @override
  void didUpdateWidget(covariant _TabNavigator oldWidget) {
    super.didUpdateWidget(oldWidget);
    _root.value = widget.child;
  }

  @override
  void dispose() {
    _root.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: widget.navigatorKey,
      observers: [widget.observer],
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (_) => ValueListenableBuilder<Widget>(
          valueListenable: _root,
          builder: (_, child, _) => child,
        ),
      ),
    );
  }
}
