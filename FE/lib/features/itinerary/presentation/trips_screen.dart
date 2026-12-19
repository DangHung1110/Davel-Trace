import 'package:flutter/material.dart';

import '../../../app_state.dart';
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
    this.onOpenManualMap,
    this.detailRequest = 0,
    this.collectionRequest = 0,
  });
  final AppState state;
  final VoidCallback onOpenMap;
  final VoidCallback? onOpenGroups;
  final Set<String> groupTripIds;
  final VoidCallback? onOpenManualMap;
  final int detailRequest;
  final int collectionRequest;

  static Future<Trip?> createTrip(BuildContext context, AppState state) async {
    if (state.isMutating || state.isPlanning) return null;
    if (state.activeProfile == null) {
      final profile = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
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
      MaterialPageRoute(builder: (_) => const TripEditor()),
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
      if (mounted && created != null) setState(() => _detail = true);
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          widget.state.errorMessage ?? 'Không thể mở chuyến đi. Hãy thử lại.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    if (_detail && state.activeTrip != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _detail = false);
        },
        child: ItineraryScreen(
          state: state,
          onOpenMap: widget.onOpenMap,
          onOpenManualMap: widget.onOpenManualMap,
          onBack: () => setState(() => _detail = false),
        ),
      );
    }
    final t = context.mvp3;
    final text = Theme.of(context).textTheme;
    return ColoredBox(
      color: t.paper,
      child: Column(
        children: [
          const AppHeader(section: 'Davel Trace', showThemeToggle: true),
          Expanded(
            child: RefreshIndicator(
              onRefresh: state.refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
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
                              if (state.trips.isNotEmpty)
                                StatusPill(
                                  label: '${state.trips.length} chuyến',
                                  background: t.ground,
                                  foreground: t.muted,
                                ),
                            ],
                          ),
                          if (state.isDemoManagement) ...[
                            const SizedBox(height: 10),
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
                          if (state.activeTrip case final featured?) ...[
                            const SizedBox(height: 16),
                            Mvp3TripCoverCard(
                              key: Key('open-trip-${featured.id}'),
                              title: featured.title,
                              subtitle:
                                  '${featured.startDate.day} – ${featured.endDate.day} thg ${featured.endDate.month}, ${featured.endDate.year} · ${featured.travelers} người',
                              height: Mvp3Spacing.tripCoverHeight,
                              onTap: state.isMutating || state.isPlanning
                                  ? null
                                  : () => _open(featured),
                            ),
                          ],
                          if (widget.onOpenGroups != null) ...[
                            const SizedBox(height: 16),
                            _GroupEntry(onTap: widget.onOpenGroups!),
                          ],
                          if (state.trips
                              .where((trip) => trip.id != state.activeTrip?.id)
                              .isNotEmpty) ...[
                            const SizedBox(height: 22),
                            SectionHeader(
                              title: widget.onOpenGroups == null
                                  ? 'Chuyến đã lưu'
                                  : 'Chuyến do bạn tạo',
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                if (state.trips.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverToBoxAdapter(
                      child: SurfaceCard(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          children: [
                            const IconBadge(
                              icon: Icons.luggage_rounded,
                              size: 52,
                              iconSize: 26,
                              radius: 15,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              widget.onOpenGroups == null
                                  ? 'Chưa có chuyến đi'
                                  : 'Bạn chưa tạo chuyến nào',
                              style: text.titleMedium,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Tạo chuyến để chọn ngày đi và lên lịch khám phá.',
                              style: text.bodyMedium,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList.builder(
                    itemCount: state.trips
                        .where((trip) => trip.id != state.activeTrip?.id)
                        .length,
                    itemBuilder: (context, index) {
                      final otherTrips = state.trips
                          .where((trip) => trip.id != state.activeTrip?.id)
                          .toList();
                      final trip = otherTrips[index];
                      return Padding(
                        key: ValueKey(trip.id),
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _TripCard(
                          trip: trip,
                          selected: state.activeTrip?.id == trip.id,
                          isGroup: widget.groupTripIds.contains(trip.id),
                          onTap: state.isMutating || state.isPlanning
                              ? null
                              : () => _open(trip),
                        ),
                      );
                    },
                  ),
                ),
                if (state.archivedTrips.isNotEmpty ||
                    state.deletedTrips.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: TripArchiveButton(state: state),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ],
            ),
          ),
        ),
        StickyBottomBar(
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('create-trip-button'),
              onPressed: state.isMutating || state.isPlanning ? null : _create,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Tạo chuyến đi'),
            ),
          ),
        ),
      ],
    ),
    );
  }
}

class _GroupEntry extends StatelessWidget {
  const _GroupEntry({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return HeroBannerCard(
      padding: EdgeInsets.zero,
      radius: 18,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('open-group-trips'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.groups_rounded,
                    color: Colors.white,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Chuyến đi nhóm',
                        style: text.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Cùng chọn lịch, trò chuyện và chia chi phí',
                        style: text.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.86),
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
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.arrow_forward_rounded,
                    color: Colors.white,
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

class _TripCard extends StatelessWidget {
  const _TripCard({
    required this.trip,
    required this.selected,
    required this.isGroup,
    required this.onTap,
  });
  final Trip trip;
  final bool selected;
  final bool isGroup;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final days = trip.endDate.difference(trip.startDate).inDays + 1;
    return SurfaceCard(
      elevated: true,
      radius: 18,
      borderColor: selected ? AppColors.primary : AppColors.outline,
      padding: EdgeInsets.zero,
      child: InkWell(
        key: Key('open-trip-${trip.id}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconBadge(
                    icon: isGroup
                        ? Icons.groups_rounded
                        : Icons.luggage_rounded,
                    background: isGroup
                        ? AppColors.tertiarySoft
                        : AppColors.sand,
                    foreground: isGroup
                        ? AppColors.tertiary
                        : AppColors.primary,
                    size: 42,
                    iconSize: 21,
                    radius: 13,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          trip.title,
                          style: text.titleMedium?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.calendar_today_rounded,
                              size: 13,
                              color: AppColors.subtle,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                '${_date(trip.startDate)} – ${_date(trip.endDate)}',
                                style: AppTheme.numeric(text.bodySmall),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.subtle,
                    size: 22,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  StatusPill(
                    icon: Icons.wb_sunny_outlined,
                    label: '$days ngày',
                    background: AppColors.surfaceLow,
                    foreground: AppColors.muted,
                  ),
                  StatusPill(
                    icon: Icons.people_outline_rounded,
                    label: '${trip.travelers} người',
                    background: AppColors.surfaceLow,
                    foreground: AppColors.muted,
                  ),
                  StatusPill(
                    icon: Icons.payments_outlined,
                    label: moneyVnd(trip.budgetVnd),
                    background: AppColors.surfaceLow,
                    foreground: AppColors.ink,
                  ),
                  if (isGroup)
                    const StatusPill(
                      icon: Icons.groups_outlined,
                      label: 'Chuyến nhóm',
                      background: AppColors.tertiarySoft,
                      foreground: AppColors.tertiary,
                    ),
                  if (selected)
                    const StatusPill(
                      icon: Icons.check_circle_rounded,
                      label: 'Đang xem',
                      background: AppColors.sand,
                      foreground: AppColors.primaryDark,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _date(DateTime date) => '${date.day}/${date.month}/${date.year}';
}
