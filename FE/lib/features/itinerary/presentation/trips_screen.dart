import 'package:flutter/material.dart';

import '../../../app_state.dart';
import '../../../core/networking/api_client.dart';
import '../../../shared/widgets/app_alerts.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/mvp3_components.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';
import '../../profile/profile.dart';
import 'itinerary_screen.dart';

class TripsScreen extends StatefulWidget {
  const TripsScreen({
    super.key,
    required this.state,
    required this.onOpenMap,
    this.onOpenGroups,
    this.groupTripIds = const {},
    this.groupApi,
    this.onOpenManualMap,
    this.onFocusStopOnMap,
    this.onRefreshGroups,
    this.detailRequest = 0,
    this.collectionRequest = 0,
  });
  final AppState state;
  final VoidCallback onOpenMap;
  final VoidCallback? onOpenGroups;
  final Set<String> groupTripIds;
  final ApiClient? groupApi;
  final VoidCallback? onOpenManualMap;
  final void Function(int stopIndex, {bool manualRoute})? onFocusStopOnMap;
  final VoidCallback? onRefreshGroups;
  final int detailRequest;
  final int collectionRequest;

  static Future<Trip?> createTrip(
    BuildContext context,
    AppState state, {
    bool isGroup = false,
  }) async {
    if (state.isMutating || state.isPlanning) return null;
    if (state.activeProfile == null) {
      final profile = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => const ProfileEditor(),
      );
      if (profile == null || !context.mounted) return null;
      await state.createProfile(profile);
    }
    if (!context.mounted) return null;
    final data = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => TripEditor(isGroupTrip: isGroup)),
    );
    if (data == null || !context.mounted) return null;
    final previous = state.activeTrip?.id;
    await state.createTrip(data);
    final created = state.activeTrip;
    return created?.id == previous ? null : created;
  }

  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  late bool _detail = widget.detailRequest > 0;
  int _filterIndex = 0;

  String _formatDateRange(Trip trip) {
    final s = trip.startDate;
    final e = trip.endDate;
    if (s.year == e.year && s.month == e.month && s.day == e.day) {
      return '${s.day} thg ${s.month}, ${s.year}';
    }
    if (s.year == e.year && s.month == e.month) {
      return '${s.day} – ${e.day} thg ${e.month}, ${e.year}';
    }
    return '${s.day}/${s.month} – ${e.day}/${e.month}/${e.year}';
  }

  List<Trip> _filteredTrips(List<Trip> trips) {
    if (_filterIndex == 0) return trips;
    final today = DateTime.now();
    final cutoff = DateTime(today.year, today.month, today.day);
    if (_filterIndex == 1) {
      return trips.where((t) => !t.endDate.isBefore(cutoff)).toList();
    }
    return trips.where((t) => t.endDate.isBefore(cutoff)).toList();
  }

  @override
  void didUpdateWidget(covariant TripsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.detailRequest != widget.detailRequest) _detail = true;
    if (oldWidget.collectionRequest != widget.collectionRequest) {
      _detail = false;
    }
  }

  Future<void> _create() async {
    try {
      final created = await TripsScreen.createTrip(context, widget.state);
      if (mounted && created != null) {
        setState(() => _detail = true);
        showAppSuccess(context, 'Đã tạo chuyến đi "${created.title}".');
      }
    } catch (_) {
      _error();
    }
  }

  Future<void> _open(Trip trip) async {
    try {
      await widget.state.selectTrip(trip);
      if (mounted) setState(() => _detail = true);
    } catch (_) {
      _error();
    }
  }

  void _error() {
    if (!mounted) return;
    showAppError(
      context,
      widget.state.errorMessage ?? 'Không thể mở chuyến đi. Hãy thử lại.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final personalTrips = state.trips
        .where((trip) => !widget.groupTripIds.contains(trip.id))
        .toList();
    final activeTrip = state.activeTrip;
    final activeIsGroup =
        activeTrip != null && widget.groupTripIds.contains(activeTrip.id);
    if ((activeTrip == null || activeIsGroup) && _detail) {
      _detail = false;
    }
    if (_detail && activeTrip != null && !activeIsGroup) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _detail = false);
        },
        child: ItineraryScreen(
          state: state,
          groupApi: null,
          onOpenMap: widget.onOpenMap,
          onOpenManualMap: widget.onOpenManualMap,
          onFocusStopOnMap: widget.onFocusStopOnMap,
          onBack: () => setState(() => _detail = false),
        ),
      );
    }
    final t = context.mvp3;
    final text = Theme.of(context).textTheme;
    final filteredTrips = _filteredTrips(personalTrips);
    final savedTrips = filteredTrips;
    return ColoredBox(
      color: t.paper,
      child: Column(
        children: [
          const AppHeader(section: 'Davel Trace'),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                await state.refresh();
                widget.onRefreshGroups?.call();
              },
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Text(
                                  'Chuyến đi của bạn',
                                  style: text.headlineMedium,
                                ),
                              ),
                              if (personalTrips.isNotEmpty)
                                StatusPill(
                                  label: '${personalTrips.length} chuyến',
                                  background: t.ground,
                                  foreground: t.muted,
                                ),
                            ],
                          ),
                          if (personalTrips.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Mvp3ChoiceChipRow(
                              items: const ['Tất cả', 'Sắp tới', 'Đã đi'],
                              selectedIndices: {_filterIndex},
                              onSelected: (i) =>
                                  setState(() => _filterIndex = i),
                            ),
                          ],
                          if (state.isDemoManagement) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: t.toneAt(3).background,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    size: 16,
                                    color: t.toneAt(3).foreground,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Bạn đang xem thử. Thay đổi chỉ lưu trên thiết bị này.',
                                      key: const Key('trip-demo-notice'),
                                      style: TextStyle(
                                        color: t.toneAt(3).foreground,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          Mvp3DaNangShowcaseBanner(
                            key: const Key('danang-showcase-banner'),
                            height: MediaQuery.sizeOf(context).height < 680
                                ? 188
                                : 228,
                            onTap: widget.onOpenMap,
                          ),
                          if (widget.onOpenGroups != null) ...[
                            const SizedBox(height: 16),
                            _GroupEntry(
                              onTap: widget.onOpenGroups!,
                              groupCount: widget.groupTripIds.length,
                            ),
                          ],
                          if (savedTrips.isNotEmpty) ...[
                            const SizedBox(height: 18),
                            Mvp3SectionHeading(
                              title: 'Lịch cá nhân đã lưu',
                              trailingText: '${savedTrips.length} lịch',
                            ),
                            for (
                              var index = 0;
                              index < savedTrips.length;
                              index++
                            ) ...[
                              () {
                                final trip = savedTrips[index];
                                final isActiveTrip =
                                    trip.id == state.activeTrip?.id;
                                final savedCount = isActiveTrip
                                    ? (state
                                              .savedPlanForSelectedDay
                                              ?.plan
                                              .activities
                                              .length ??
                                          0)
                                    : 0;
                                final manualCount = isActiveTrip
                                    ? (state.itinerary?.activities.length ?? 0)
                                    : 0;
                                final stopCount = savedCount > 0
                                    ? savedCount
                                    : manualCount;
                                final subtitleParts = [
                                  _formatDateRange(trip),
                                  if (stopCount > 0)
                                    '$stopCount điểm'
                                  else
                                    '${trip.travelers} người',
                                ];
                                return Mvp3ListRow(
                                  key: Key('open-trip-${trip.id}'),
                                  icon: Icons.calendar_today_rounded,
                                  toneIndex: index % 4,
                                  title: trip.title,
                                  subtitle: subtitleParts.join(' · '),
                                  showDivider: index < savedTrips.length - 1,
                                  onTap: state.isMutating || state.isPlanning
                                      ? null
                                      : () => _open(trip),
                                );
                              }(),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (personalTrips.isEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      sliver: SliverToBoxAdapter(
                        child: SurfaceCard(
                          padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
                          child: Column(
                            children: [
                              const IconBadge(
                                icon: Icons.luggage_rounded,
                                size: 54,
                                iconSize: 27,
                                radius: 16,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                widget.onOpenGroups == null
                                    ? 'Chưa có chuyến đi'
                                    : 'Bạn chưa có chuyến cá nhân nào',
                                style: text.titleMedium,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Tạo chuyến để chọn ngày đi và lên lịch khám phá Đà Nẵng.',
                                style: text.bodyMedium,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 18),
                              FilledButton.icon(
                                key: const Key('create-trip-button'),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 46),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 22,
                                    vertical: 12,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: state.isMutating || state.isPlanning
                                    ? null
                                    : _create,
                                icon: const Icon(
                                  Icons.add_location_alt_outlined,
                                  size: 19,
                                ),
                                label: const Text('Tạo chuyến đi'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else ...[
                    if (savedTrips.isEmpty)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        sliver: SliverToBoxAdapter(
                          child: SurfaceCard(
                            padding: const EdgeInsets.all(18),
                            child: Text(
                              'Chưa có chuyến nào trong mục này.',
                              style: text.bodyMedium,
                            ),
                          ),
                        ),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                      sliver: SliverToBoxAdapter(
                        child: Center(
                          child: FilledButton.icon(
                            key: const Key('create-trip-button'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 46),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: 12,
                              ),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: state.isMutating || state.isPlanning
                                ? null
                                : _create,
                            icon: const Icon(
                              Icons.add_location_alt_outlined,
                              size: 19,
                            ),
                            label: const Text('Tạo chuyến đi'),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (state.archivedTrips.isNotEmpty ||
                      state.deletedTrips.isNotEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: TripArchiveButton(
                          state: state,
                          groupTripIds: widget.groupTripIds,
                          onRestored: () {
                            widget.onRefreshGroups?.call();
                            if (mounted) setState(() => _detail = true);
                          },
                        ),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 88)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupEntry extends StatelessWidget {
  const _GroupEntry({required this.onTap, this.groupCount = 0});
  final VoidCallback onTap;
  final int groupCount;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = context.mvp3;
    return SurfaceCard(
      color: t.soft,
      borderColor: t.accent.withValues(alpha: 0.14),
      padding: EdgeInsets.zero,
      radius: 16,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('open-group-trips'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: t.accent.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  alignment: Alignment.center,
                  child: Icon(Icons.groups_rounded, color: t.accent, size: 23),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Chuyến đi nhóm',
                              style: text.titleMedium?.copyWith(
                                color: t.accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (groupCount > 0) ...[
                            const SizedBox(width: 8),
                            Container(
                              key: const Key('group-trips-count-badge'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: t.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '$groupCount nhóm',
                                style: text.labelSmall?.copyWith(
                                  color: t.accent,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Cùng chọn lịch, trò chuyện và chia chi phí',
                        style: text.bodySmall?.copyWith(
                          color: t.ink.withValues(alpha: 0.72),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: t.accent.withValues(alpha: .12),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    color: t.accent,
                    size: 18,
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
