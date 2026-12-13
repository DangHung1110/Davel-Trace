import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app_state.dart';
import '../../../core/networking/api_client.dart';
import '../../../theme/app_theme.dart';
import '../../auth/auth.dart';
import '../../expenses/expenses.dart';
import '../../groups/groups.dart';
import '../../itinerary/itinerary.dart';
import '../../management/domain/models.dart';
import '../../map/map.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.state, this.auth, this.api});
  final AppState state;
  final AuthController? auth;
  final ApiClient? api;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const _tabDestinations = [1, 0, 3, 4];

  int _selectedIndex = 0;
  int _tripDetailRequest = 0;
  int _tripCollectionRequest = 0;
  final Set<int> _visited = {0};
  bool _showManualRoute = false;
  bool _openingPlanner = false;
  Set<String> _groupTripIds = const {};

  @override
  void initState() {
    super.initState();
    unawaited(_loadGroupTripIds());
  }

  @override
  void didUpdateWidget(covariant MainShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.api != oldWidget.api || widget.state != oldWidget.state) {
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
    } catch (_) {
      // The group workspace has its own error and retry states.
    }
  }

  void _select(int index, {bool manualRoute = false}) {
    setState(() {
      _selectedIndex = index;
      _visited.add(index);
      if (index == 1) _showManualRoute = manualRoute;
    });
    if (index == 1 &&
        (manualRoute || widget.state.savedPlanForSelectedDay == null)) {
      widget.state.loadRoutePreview();
    }
  }

  void _openItineraryFromMap() {
    if (widget.state.activeTrip == null) {
      _tripCollectionRequest++;
    } else {
      _tripDetailRequest++;
    }
    _select(0);
  }

  Future<Trip?> _choosePlanningTrip(AppState state) async {
    if (state.trips.isEmpty) return TripsScreen.createTrip(context, state);
    final selected = await showModalBottomSheet<Trip>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(
                'Chọn chuyến để lập lịch',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
            ),
            for (final trip in state.trips)
              ListTile(
                key: ValueKey('plan-trip-${trip.id}'),
                leading: Icon(
                  _groupTripIds.contains(trip.id)
                      ? Icons.groups_outlined
                      : Icons.luggage_outlined,
                ),
                title: Text(trip.title),
                subtitle: Text(
                  '${trip.startDate.day}/${trip.startDate.month}/${trip.startDate.year} · ${trip.travelers} người',
                ),
                onTap: () => Navigator.pop(sheetContext, trip),
              ),
          ],
        ),
      ),
    );
    if (!mounted || !identical(state, widget.state) || selected == null) {
      return null;
    }
    await state.selectTrip(selected);
    return state.activeTrip;
  }

  Future<void> _openPlanner() async {
    final state = widget.state;
    if (_openingPlanner || state.isMutating) return;
    _openingPlanner = true;
    try {
      final trip = state.activeTrip ?? await _choosePlanningTrip(state);
      if (!mounted || !identical(state, widget.state) || trip == null) return;
      final group = _groupTripIds.contains(trip.id);
      if (group && !state.trips.any((owned) => owned.id == trip.id)) {
        await _openGroups();
        return;
      }
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              PlanningScreen(state: state, groupApi: group ? widget.api : null),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            state.errorMessage ?? 'Không thể mở phần lập lịch. Hãy thử lại.',
          ),
        ),
      );
    } finally {
      _openingPlanner = false;
    }
  }

  Future<void> _openGroups({bool expenses = false}) async {
    final api = widget.api;
    if (api == null) {
      final auth = widget.auth;
      if (auth?.status != AuthStatus.demo) return;
      final signIn = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Đi cùng gia đình và bạn bè'),
          content: const Text(
            'Đăng nhập để tạo chuyến nhóm hoặc tham gia bằng mã mời.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Quay lại'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Đăng nhập'),
            ),
          ],
        ),
      );
      if (mounted && signIn == true) auth!.leaveDemo();
      return;
    }
    final state = widget.state;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (routeContext) => AnimatedBuilder(
          animation: state,
          builder: (context, _) => GroupTripsScreen(
            api: api,
            ownedTrips: state.trips,
            openExpensesOnSelection: expenses,
            createTrip: () => TripsScreen.createTrip(context, state),
            editTrip: (id) async {
              final (trip, _, _) = await state.repository.getTrip(id);
              if (!routeContext.mounted) return;
              await state.selectTrip(trip);
              if (!routeContext.mounted || state.activeTrip?.id != id) return;
              await ItineraryScreen(
                state: state,
                onOpenMap: () => _select(1),
              ).openTripEditor(routeContext, trip: state.activeTrip!);
            },
            openPlanning: (id) async {
              final trip =
                  state.trips.where((trip) => trip.id == id).firstOrNull ??
                  (await state.repository.getTrip(id)).$1;
              if (!routeContext.mounted) return;
              await state.selectTrip(trip);
              if (!routeContext.mounted || state.activeTrip?.id != id) return;
              await Navigator.of(routeContext).push<void>(
                MaterialPageRoute(
                  builder: (_) => PlanningScreen(state: state, groupApi: api),
                ),
              );
            },
            openReplan: (id) async {
              final trip =
                  state.trips.where((trip) => trip.id == id).firstOrNull ??
                  (await state.repository.getTrip(id)).$1;
              if (!routeContext.mounted) return;
              await state.selectTrip(trip);
              if (!routeContext.mounted || state.activeTrip?.id != id) return;
              await Navigator.of(routeContext).push<void>(
                MaterialPageRoute(
                  builder: (_) => GroupReplanScreen(
                    state: state,
                    api: api,
                    trip: state.activeTrip!,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    if (mounted) unawaited(_loadGroupTripIds());
    if (mounted &&
        identical(state, widget.state) &&
        widget.auth?.status == AuthStatus.authenticated) {
      await state.refresh();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) => _buildShell(),
  );

  Widget _buildShell() {
    final state = widget.state;
    final savedPlan = state.savedPlanForSelectedDay;
    final stops = state.activitiesForSelectedDay
        .where((activity) => activity.poiId != null)
        .map(
          (activity) => MapStop.fromActivity(
            activity,
            place: state.mapPlaces[activity.poiId],
          ),
        )
        .where((stop) => stop.hasLocation)
        .toList();
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: Column(
          children: [
            if (state.isMutating) const LinearProgressIndicator(minHeight: 2),
            if (state.syncStatus case final sync?
                when sync.usingStaleCache ||
                    sync.pendingCount > 0 ||
                    sync.conflictCount > 0 ||
                    sync.failedCount > 0)
              OfflineSyncBanner(state: state),
            if (state.errorMessage != null)
              _StaleDataBanner(
                message: state.errorMessage!,
                onRetry: state.refresh,
              ),
            Expanded(
              child: IndexedStack(
                index: _selectedIndex,
                children: [
                  TripsScreen(
                    state: state,
                    onOpenGroups: widget.auth == null ? null : _openGroups,
                    groupTripIds: _groupTripIds,
                    groupApi: widget.api,
                    onOpenMap: () => _select(1),
                    onOpenManualMap: () => _select(1, manualRoute: true),
                    detailRequest: _tripDetailRequest,
                    collectionRequest: _tripCollectionRequest,
                  ),
                  if (_visited.contains(1) &&
                      savedPlan != null &&
                      !_showManualRoute)
                    PlannedRouteMap(
                      key: ValueKey((
                        savedPlan.versionId,
                        state.selectedTripDate,
                      )),
                      plan: savedPlan.plan,
                      tripId: savedPlan.tripId,
                      repository: state.repository,
                      resolvePlace: (id) async =>
                          state.mapPlaces[id] ??
                          await state.repository.getPoiDetails(id),
                      title: state.activeTrip!.title,
                      isActive: _selectedIndex == 1,
                      onBack: _openItineraryFromMap,
                    )
                  else if (_visited.contains(1))
                    MapScreen(
                      isActive: _selectedIndex == 1,
                      stops: stops,
                      planRevision: state.itinerary?.version ?? 0,
                      tripTitle: state.activeTrip?.title,
                      routePreview: state.routePreview,
                      searchPlaces: state.repository.searchPois,
                      onOpenItinerary: _openItineraryFromMap,
                    )
                  else
                    const SizedBox.shrink(),
                  ExpensesScreen(
                    state: state,
                    onOpenGroupExpenses: widget.auth == null
                        ? null
                        : () => _openGroups(expenses: true),
                    onOpenTrips: () {
                      _tripCollectionRequest++;
                      _select(0);
                    },
                  ),
                  AccountScreen(state: state, controller: widget.auth),
                ],
              ),
            ),
            DecoratedBox(
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.outline)),
              ),
              child: NavigationBar(
                selectedIndex: _tabDestinations[_selectedIndex],
                onDestinationSelected: (index) {
                  HapticFeedback.selectionClick();
                  if (index == 2) {
                    unawaited(_openPlanner());
                    return;
                  }
                  final tab = _tabDestinations.indexOf(index);
                  if (tab == 0) _tripCollectionRequest++;
                  _select(tab);
                },
                destinations: const [
                  NavigationDestination(
                    key: Key('map-tab'),
                    icon: Icon(Icons.map_outlined, size: 22),
                    selectedIcon: Icon(Icons.map_rounded, size: 22),
                    label: 'Bản đồ',
                  ),
                  NavigationDestination(
                    key: Key('itinerary-tab'),
                    icon: Icon(Icons.explore_outlined, size: 22),
                    selectedIcon: Icon(Icons.explore_rounded, size: 22),
                    label: 'Chuyến đi',
                  ),
                  NavigationDestination(
                    key: Key('planner-tab'),
                    icon: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                        border: Border.fromBorderSide(
                          BorderSide(color: AppColors.primaryDark, width: 1.5),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primaryDark,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: SizedBox.square(
                        dimension: 38,
                        child: Icon(
                          Icons.route_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                    label: 'Lập lịch',
                  ),
                  NavigationDestination(
                    key: Key('expenses-tab'),
                    icon: Icon(Icons.account_balance_wallet_outlined, size: 22),
                    selectedIcon: Icon(
                      Icons.account_balance_wallet_rounded,
                      size: 22,
                    ),
                    label: 'Chi tiêu',
                  ),
                  NavigationDestination(
                    key: Key('profile-tab'),
                    icon: Icon(Icons.person_outline_rounded, size: 22),
                    selectedIcon: Icon(Icons.person_rounded, size: 22),
                    label: 'Tài khoản',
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

class OfflineSyncBanner extends StatelessWidget {
  const OfflineSyncBanner({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final sync = state.syncStatus!;
    final hasConflict = sync.conflictCount > 0 || sync.failedCount > 0;
    final title = hasConflict
        ? '${sync.conflictCount + sync.failedCount} thay đổi cần xử lý'
        : sync.pendingCount > 0
        ? '${sync.pendingCount} thay đổi đang chờ lưu'
        : 'Đang xem bản lưu trên thiết bị';
    return Material(
      key: const Key('offline-sync-banner'),
      color: hasConflict ? const Color(0xFFFFE4E6) : AppColors.surfaceLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
        child: Row(
          children: [
            Icon(
              hasConflict
                  ? Icons.sync_problem_rounded
                  : Icons.cloud_off_outlined,
              color: hasConflict ? Colors.red.shade700 : AppColors.primary,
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
                                  backgroundColor: AppColors.error,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Dùng bản đã lưu'),
                              ),
                            ],
                          ),
                        );
                        if (discard == true && context.mounted) {
                          await state.discardOfflineConflicts();
                        }
                      },
                child: const Text('Xem lựa chọn'),
              )
            else
              TextButton(
                key: const Key('sync-offline-changes-button'),
                onPressed: state.isMutating
                    ? null
                    : () => unawaited(state.synchronizeOfflineChanges()),
                child: const Text('Đồng bộ'),
              ),
          ],
        ),
      ),
    );
  }
}

class _StaleDataBanner extends StatelessWidget {
  const _StaleDataBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('stale-data-error-banner'),
    color: const Color(0xFFFFF7ED),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Row(
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            color: AppColors.warning,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$message Dữ liệu gần nhất vẫn được giữ.',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            key: const Key('retry-stale-data-button'),
            onPressed: onRetry,
            child: const Text('Thử lại'),
          ),
        ],
      ),
    ),
  );
}
