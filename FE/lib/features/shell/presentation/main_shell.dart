import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../app_state.dart';
import '../../../core/networking/api_client.dart';
import '../../../shared/widgets/mvp3_components.dart';
import '../../../theme/app_theme.dart';
import '../../auth/auth.dart';
import '../../expenses/expenses.dart';
import '../../groups/groups.dart';
import '../../itinerary/itinerary.dart';
import '../../management/domain/models.dart';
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
  Set<String> _groupTripIds = const {};

  @override
  void initState() {
    super.initState();
    unawaited(_loadGroupTripIds());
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
    _tripDetailRequest++;
    _select(0);
  }

  Future<void> _openQuickPlanning() async {
    final state = widget.state;
    if (state.activeTrip == null) {
      final created = await TripsScreen.createTrip(context, state);
      if (!mounted || created == null) return;
    }
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PlanningScreen(state: state, groupApi: widget.api),
      ),
    );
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
    builder: (context, _) => _buildShell(context),
  );

  Widget _buildShell(BuildContext context) {
    final t = context.mvp3;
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

    final pages = IndexedStack(
      index: _selectedIndex,
      children: [
        TripsScreen(
          state: state,
          onOpenGroups: widget.auth == null ? null : _openGroups,
          groupTripIds: _groupTripIds,
          onOpenMap: () => _select(1),
          onOpenManualMap: () => _select(1, manualRoute: true),
          detailRequest: _tripDetailRequest,
          collectionRequest: _tripCollectionRequest,
        ),
        if (_visited.contains(1) && savedPlan != null && !_showManualRoute)
          PlannedRouteMap(
            key: ValueKey((savedPlan.versionId, state.selectedTripDate)),
            plan: savedPlan.plan,
            tripId: savedPlan.tripId,
            repository: state.repository,
            resolvePlace: (id) async =>
                state.mapPlaces[id] ?? await state.repository.getPoiDetails(id),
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
        if (state.errorMessage != null)
          _StaleDataBanner(
            message: state.errorMessage!,
            onRetry: state.refresh,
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
          return Scaffold(
            key: const Key('desktop-shell'),
            backgroundColor: t.ground,
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(Mvp3Spacing.desktopPadding),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _DesktopSidebar(
                      selectedIndex: _selectedIndex,
                      hasGroups: widget.auth != null,
                      onSelect: (index) {
                        HapticFeedback.selectionClick();
                        if (index == 0) _tripCollectionRequest++;
                        _select(index);
                      },
                      onOpenPlanning: _openQuickPlanning,
                      onOpenGroups: _openGroups,
                    ),
                    const SizedBox(width: Mvp3Spacing.desktopGap),
                    if (isMap)
                      // MVP2 Desktop "Bản đồ 3D & Lịch trình" split view
                      Expanded(
                        child: _DesktopPanel(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (showThirdColumn)
                                _Mvp2DesktopMapSidebar(
                                  state: state,
                                  onOpenPlanning: _openQuickPlanning,
                                  onOpenItinerary: _openItineraryFromMap,
                                ),
                              Expanded(
                                child: Column(
                                  children: [
                                    statusBanners,
                                    Expanded(child: pages),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else ...[
                      if (showThirdColumn)
                        SizedBox(
                          width: Mvp3Spacing.desktopSectionWidth,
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
                  ],
                ),
              ),
            ),
          );
        }

        // Phone / narrow viewport (< 960px): exact MVP 3 mobile chrome
        // Keep a single Stack tree so switching to/from Map preserves
        // IndexedStack state (e.g., TripsScreen._detail).
        final isMap = _selectedIndex == 1;
        return Scaffold(
          key: const Key('phone-shell'),
          backgroundColor: t.paper,
          body: SafeArea(
            child: Stack(
              children: [
                Column(
                  children: [
                    statusBanners,
                    Expanded(child: pages),
                    if (!isMap)
                      _PhoneBottomBar(
                        selectedIndex: _selectedIndex,
                        onSelect: (index) {
                          HapticFeedback.selectionClick();
                          if (index == 0) _tripCollectionRequest++;
                          _select(index);
                        },
                        onCenterAction: _openQuickPlanning,
                      ),
                  ],
                ),
                if (isMap)
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 14,
                    child: PointerInterceptor(
                      child: _PhoneFloatingMapDock(
                        selectedIndex: _selectedIndex,
                        onSelect: (index) {
                          HapticFeedback.selectionClick();
                          if (index == 0) _tripCollectionRequest++;
                          _select(index);
                        },
                        onCenterAction: _openQuickPlanning,
                      ),
                    ),
                  ),
              ],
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
    final m2 = context.mvp2Map;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: m2.surface,
        borderRadius: BorderRadius.circular(Mvp3Radii.panel),
        border: Border.all(color: m2.borderTactile, width: 1.5),
        boxShadow: m2.tactileShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Mvp3Radii.panel - 1.5),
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
              icon: Icons.auto_awesome_outlined,
              selectedIcon: Icons.auto_awesome_rounded,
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

/// MVP2 Desktop "Bản đồ 3D & Lịch trình" left split panel (310px):
/// Header + trip summary stats (mono) + Day tabs + numbered MVP2 stop list.
class _Mvp2DesktopMapSidebar extends StatelessWidget {
  const _Mvp2DesktopMapSidebar({
    required this.state,
    required this.onOpenPlanning,
    required this.onOpenItinerary,
  });

  final AppState state;
  final VoidCallback onOpenPlanning;
  final VoidCallback onOpenItinerary;

  String _hhmm(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final m2 = context.mvp2Map;
    final trip = state.activeTrip;
    final dates = state.tripDates;
    final selectedDate = state.selectedTripDate;
    final activities = state.activitiesForSelectedDay;
    final km = state.routePreview != null && state.routePreview!.distanceM > 0
        ? '${(state.routePreview!.distanceM / 1000).toStringAsFixed(1)} km'
        : null;

    return Container(
      width: 310,
      decoration: BoxDecoration(
        color: m2.surface,
        border: Border(right: BorderSide(color: m2.border, width: 1.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'Davel-Trace',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: m2.ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: onOpenPlanning,
                  borderRadius: BorderRadius.circular(Mvp2MapTokens.rPill),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: m2.surface,
                      borderRadius: BorderRadius.circular(Mvp2MapTokens.rPill),
                      border: Border.all(color: m2.borderTactile, width: 1.5),
                    ),
                    child: Text(
                      'Tinh chỉnh',
                      style: TextStyle(
                        color: m2.ink,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: m2.border),
          if (trip != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: m2.surfaceMuted,
                border: Border(bottom: BorderSide(color: m2.border)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trip.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: m2.ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 12,
                    children: [
                      Text(
                        '${activities.length} điểm',
                        style: Mvp2MapTokens.mono(
                          TextStyle(fontSize: 11.5, color: m2.inkMuted),
                        ),
                      ),
                      if (trip.budgetVnd > 0)
                        Text(
                          moneyVnd(trip.budgetVnd),
                          style: Mvp2MapTokens.mono(
                            TextStyle(fontSize: 11.5, color: m2.inkMuted),
                          ),
                        ),
                      if (km != null)
                        Text(
                          km,
                          style: Mvp2MapTokens.mono(
                            TextStyle(fontSize: 11.5, color: m2.inkMuted),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          if (dates.isNotEmpty)
            Container(
              decoration: BoxDecoration(
                color: m2.surface,
                border: Border(bottom: BorderSide(color: m2.border)),
              ),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < dates.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 16),
                        child: InkWell(
                          onTap: () => state.selectTripDate(dates[i]),
                          child: Container(
                            padding: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: selectedDate == dates[i]
                                      ? m2.primary
                                      : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                            ),
                            child: Text(
                              'Ngày ${i + 1}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: selectedDate == dates[i]
                                    ? m2.primary
                                    : m2.inkSubtle,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: activities.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Mvp3StateNotice(
                      icon: Icons.map_outlined,
                      message: 'Chưa có điểm dừng',
                      actionLabel: 'Mở lịch trình',
                      onAction: onOpenItinerary,
                    ),
                  )
                : ListView.separated(
                    itemCount: activities.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: m2.border),
                    itemBuilder: (context, index) {
                      final item = activities[index];
                      final active = index == 0;
                      final dotColor = m2.poiColorForCategory(item.category);
                      return InkWell(
                        onTap: onOpenItinerary,
                        child: Container(
                          color: active ? m2.primarySoft : m2.surface,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 24,
                                height: 24,
                                margin: const EdgeInsets.only(top: 2),
                                decoration: BoxDecoration(
                                  color: active ? m2.primary : m2.surface,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: m2.borderTactile,
                                    width: 1.5,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '${index + 1}',
                                  style: Mvp2MapTokens.mono(
                                    TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: active ? m2.primaryInk : m2.ink,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: m2.ink,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        if (item.estimatedCostVnd > 0)
                                          Text(
                                            moneyVnd(item.estimatedCostVnd),
                                            style: Mvp2MapTokens.mono(
                                              TextStyle(
                                                color: m2.ink,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        Text(
                                          _hhmm(item.startAt),
                                          style: Mvp2MapTokens.mono(
                                            TextStyle(
                                              color: m2.inkSubtle,
                                              fontSize: 11.5,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          width: 7,
                                          height: 7,
                                          decoration: BoxDecoration(
                                            color: dotColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            item.category,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: m2.inkSubtle,
                                              fontSize: 11.5,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Contextual right-hand panel on Desktop (`article` in FE_preview/board.css).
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
    final nights = (days - 1).clamp(0, 364);
    return '${s.day} – ${e.day} thg ${e.month}, ${e.year} · $days ngày $nights đêm';
  }

  String _hhmm(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final trip = state.activeTrip;
    final activities = state.activitiesForSelectedDay;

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
                  '${trip.startDate.day} – ${trip.endDate.day} tháng ${trip.endDate.month}',
              subtitle:
                  '${(trip.endDate.difference(trip.startDate).inDays + 1).clamp(1, 365)} ngày · ${trip.dayStart.substring(0, 5)} – ${trip.dayEnd.substring(0, 5)}',
              toneIndex: 0,
            ),
            Mvp3ListRow(
              icon: Icons.groups_outlined,
              title: '${trip.travelers} người lớn',
              subtitle: 'Phương tiện: ${trip.transport}',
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
              trailingText: '${activities.length} điểm dừng',
            ),
            if (activities.isEmpty)
              Mvp3StateNotice(
                icon: Icons.explore_outlined,
                message: 'Chưa có điểm dừng cho ngày này',
                detail:
                    'Tạo lịch trình AI hoặc thêm điểm dừng để xem tuyến đường trên bản đồ.',
                actionLabel: 'Lập lịch AI',
                onAction: onOpenPlanning,
              )
            else
              for (var i = 0; i < activities.length; i++)
                Mvp3StopRow(
                  index: i + 1,
                  timeText: _hhmm(activities[i].startAt),
                  title: activities[i].title,
                  subtitle: [
                    activities[i].category,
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
              label: selectedIndex == 1 ? 'Mở chi tiết lịch trình' : 'Xem trên bản đồ 3D',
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
      constraints: const BoxConstraints(minHeight: Mvp3Spacing.standardNavHeight),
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
            message: 'Lập lịch AI',
            child: GestureDetector(
              key: const Key('quick-plan-tab'),
              onTap: onCenterAction,
              child: Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: context.mvp2Map.primary,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: context.mvp2Map.borderTactile,
                    width: 2,
                  ),
                  boxShadow: context.mvp2Map.tactileShadow,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 22,
                  color: context.mvp2Map.primaryInk,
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

/// Phone floating Forest Tactile 5-item dock on Map screen (`.page-0 footer`).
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
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: t.forestSurface,
              borderRadius: BorderRadius.circular(Mvp3Radii.full),
              border: Border.all(color: t.forestStroke, width: 1.5),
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
            bottom: 12,
            child: Tooltip(
              message: 'Lập lịch AI',
              child: GestureDetector(
                key: const Key('quick-plan-tab'),
                onTap: onCenterAction,
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: t.forest,
                    shape: BoxShape.circle,
                    border: Border.all(color: t.forestStroke, width: 2),
                    boxShadow: t.forestTactileShadow,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    size: 22,
                    color: t.onForest,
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
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(
            icon,
            size: 20,
            color: active ? t.forest : t.forestMuted,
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
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Material(
      key: const Key('stale-data-error-banner'),
      color: t.toneAt(3).background,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        child: Row(
          children: [
            Icon(
              Icons.cloud_off_outlined,
              color: t.toneAt(3).foreground,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$message Dữ liệu gần nhất vẫn được giữ.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: t.ink,
                  fontSize: 11.5,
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
}
