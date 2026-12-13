import 'package:flutter/material.dart';

import '../../../app_state.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/networking/api_client.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../groups/groups.dart';
import '../../management/domain/models.dart';
import '../../map/map.dart';
import '../../planning/planning.dart';
import '../../profile/profile.dart';
import 'hotel_picker.dart';
import 'planning_request_review.dart';
import 'personal_replan_editor.dart';

class ItineraryScreen extends StatelessWidget {
  const ItineraryScreen({
    super.key,
    required this.state,
    required this.onOpenMap,
    this.groupApi,
    this.onOpenManualMap,
    this.onBack,
  });

  final AppState state;
  final ApiClient? groupApi;
  final VoidCallback? onBack;

  Future<void> openTripEditor(BuildContext context, {Trip? trip}) =>
      _tripEditor(context, trip: trip);

  Future<void> _runAction(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (_) {
      if (context.mounted) _error(context, state.errorMessage);
    }
  }

  static Future<void> _reviewProposal(
    BuildContext context,
    AppState state, {
    bool group = false,
  }) async {
    final proposal = state.aiProposal;
    if (proposal == null) return;
    final corrections = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => PlanningRequestReview(
          values: proposal.confirmedOverrides,
          repository: state.repository,
          placeResolutions: proposal.placeResolutions,
          trip: state.activeTrip,
          useGroupDetails: group,
        ),
      ),
    );
    if (corrections != null &&
        context.mounted &&
        identical(state.aiProposal, proposal)) {
      await state.confirmAiProposalAndPlan(
        corrections: corrections,
        group: group,
      );
    }
  }

  final VoidCallback onOpenMap;
  final VoidCallback? onOpenManualMap;

  Future<void> _tripEditor(BuildContext context, {Trip? trip}) async {
    final data = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => TripEditor(trip: trip)),
    );
    if (data == null || !context.mounted) return;
    try {
      if (trip == null) {
        await state.createTrip(data);
      } else {
        await state.updateActiveTrip(data);
      }
    } on ApiException catch (error) {
      if (trip != null &&
          error.code == 'DATE_REDUCTION_CONFIRMATION_REQUIRED' &&
          context.mounted &&
          await _confirm(
            context,
            'Xóa các ngày bị rút ngắn?',
            'Các hoạt động trong những ngày bị loại khỏi chuyến đi sẽ bị xóa.',
          )) {
        await state.updateActiveTrip(data, confirmRemovedDays: true);
        return;
      }
      if (context.mounted) _error(context, state.errorMessage);
    } catch (_) {
      if (context.mounted) _error(context, state.errorMessage);
    }
  }

  Future<void> _activityEditor(
    BuildContext context, {
    ActivityItem? activity,
  }) async {
    final data = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => ActivityEditor(state: state, activity: activity),
    );
    if (data == null || !context.mounted) return;
    try {
      await state.saveActivity(existing: activity, data: data);
    } catch (_) {
      if (context.mounted) _error(context, state.errorMessage);
    }
  }

  Future<void> _deleteTrip(BuildContext context) async {
    if (!await _confirm(
      context,
      'Xóa chuyến đi?',
      'Chuyến đi sẽ vào thùng rác và có thể khôi phục trong 30 ngày.',
    )) {
      return;
    }
    try {
      await state.deleteActiveTrip();
    } catch (_) {
      if (context.mounted) _error(context, state.errorMessage);
    }
  }

  Future<void> _archiveTrip(BuildContext context) async {
    if (!await _confirm(
      context,
      'Lưu trữ chuyến đi?',
      'Dữ liệu ngày và hoạt động vẫn được giữ nguyên.',
      destructive: false,
    )) {
      return;
    }
    try {
      await state.archiveActiveTrip();
    } catch (_) {
      if (context.mounted) _error(context, state.errorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = state.activeTrip;
    final itinerary = state.itinerary;
    final dayActivities = state.activitiesForSelectedDay;
    final savedPlan = state.savedPlanForSelectedDay;
    return ColoredBox(
      color: AppColors.canvas,
      child: Column(
        children: [
          AppHeader(
            compact: true,
            section: 'Lịch trình',
            trailing: onBack == null
                ? null
                : TextButton.icon(
                    key: const Key('back-to-trips'),
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: const Text('Chuyến đi'),
                  ),
          ),
          Expanded(
            child: trip == null
                ? _NoTrip(state: state, onCreate: () => _tripEditor(context))
                : RefreshIndicator(
                    onRefresh: state.refresh,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                      children: [
                        SurfaceCard(
                          radius: 20,
                          color: AppColors.surface,
                          borderColor: AppColors.outline,
                          padding: const EdgeInsets.fromLTRB(16, 14, 10, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        trip.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge
                                            ?.copyWith(
                                              fontSize: 22,
                                              height: 1.25,
                                            ),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    key: const Key('open-trip-map-button'),
                                    tooltip: 'Mở bản đồ lịch đã lưu',
                                    onPressed: onOpenMap,
                                    style: IconButton.styleFrom(
                                      backgroundColor: AppColors.sand,
                                      foregroundColor: AppColors.primary,
                                    ),
                                    icon: const Icon(
                                      Icons.map_rounded,
                                      size: 20,
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    enabled:
                                        !state.isMutating && !state.isPlanning,
                                    tooltip: 'Tùy chọn chuyến đi',
                                    iconColor: AppColors.muted,
                                    onSelected: (value) {
                                      if (value == 'edit') {
                                        _tripEditor(context, trip: trip);
                                      }
                                      if (value == 'delete') {
                                        _deleteTrip(context);
                                      }
                                      if (value == 'archive') {
                                        _archiveTrip(context);
                                      }
                                      if (value == 'clear') {
                                        _runAction(
                                          context,
                                          state.clearActiveTrip,
                                        );
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Sửa chuyến đi'),
                                      ),
                                      PopupMenuItem(
                                        value: 'clear',
                                        child: Text('Bỏ chọn chuyến đang dùng'),
                                      ),
                                      PopupMenuItem(
                                        value: 'archive',
                                        child: Text('Lưu trữ chuyến đi'),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Xóa chuyến đi'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_today_rounded,
                                    size: 14,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '${_shortDate(trip.startDate)} đến ${_shortDate(trip.endDate)}',
                                      style: AppTheme.numeric(
                                        Theme.of(context).textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w500,
                                            ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  StatusPill(
                                    icon: Icons.schedule_rounded,
                                    label:
                                        '${trip.dayStart.substring(0, 5)}–${trip.dayEnd.substring(0, 5)}',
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
                                    background: AppColors.sand,
                                    foreground: AppColors.primaryDark,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final compactRow =
                                !state.isDemoManagement &&
                                constraints.maxWidth >= 340 &&
                                MediaQuery.textScalerOf(context).scale(14) <=
                                    17;
                            final planButton = FilledButton.icon(
                              key: const Key('open-planning-button'),
                              onPressed: state.isMutating
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => PlanningScreen(
                                          state: state,
                                          groupApi: groupApi,
                                        ),
                                      ),
                                    ),
                              icon: const Icon(Icons.route_outlined, size: 18),
                              label: Text(
                                compactRow
                                    ? 'Lập lịch'
                                    : 'Lập lịch cho chuyến đi',
                              ),
                            );
                            if (state.isDemoManagement) return planButton;
                            final aiButton = OutlinedButton.icon(
                              key: const Key('open-plan-with-ai-button'),
                              onPressed:
                                  state.isMutating ||
                                      state.isPlanning ||
                                      state.isInterpreting
                                  ? null
                                  : () => Navigator.of(context).push<void>(
                                      MaterialPageRoute(
                                        builder: (_) => PlanningScreen(
                                          state: state,
                                          groupApi: groupApi,
                                          startWithPrompt: true,
                                        ),
                                      ),
                                    ),
                              icon: const Icon(
                                Icons.chat_bubble_outline,
                                size: 18,
                                color: AppColors.primary,
                              ),
                              label: Text(
                                compactRow ? 'Hỏi AI' : 'Nhập mong muốn với AI',
                                style: const TextStyle(
                                  color: AppColors.primary,
                                ),
                              ),
                            );
                            if (compactRow) {
                              return Row(
                                children: [
                                  Expanded(flex: 11, child: planButton),
                                  const SizedBox(width: 10),
                                  Expanded(flex: 9, child: aiButton),
                                ],
                              );
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                planButton,
                                const SizedBox(height: 8),
                                aiButton,
                              ],
                            );
                          },
                        ),
                        if (itinerary != null &&
                            itinerary.warnings.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          ...itinerary.warnings.map(
                            (warning) => Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: SurfaceCard(
                                color: AppColors.warningSoft,
                                borderColor: const Color(0xFFFDE68A),
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.warning_amber_rounded,
                                      color: AppColors.warning,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        warning,
                                        style: const TextStyle(
                                          color: AppColors.ink,
                                          fontSize: 12.5,
                                          height: 1.4,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        if (state.tripDates.length > 1) ...[
                          _DaySelector(state: state),
                          const SizedBox(height: 16),
                        ],
                        SectionHeader(
                          title: 'Lịch trình trong ngày',
                          trailing: savedPlan != null
                              ? const StatusPill(
                                  icon: Icons.check_circle_rounded,
                                  label: 'Đã lưu',
                                  background: AppColors.successSoft,
                                  foreground: AppColors.success,
                                )
                              : null,
                        ),
                        const SizedBox(height: 12),
                        if (savedPlan != null)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final (index, activity)
                                  in savedPlan.plan.activities.indexed)
                                _PlannedStopTimelineRow(
                                  index: index,
                                  isLast:
                                      index ==
                                      savedPlan.plan.activities.length - 1,
                                  name:
                                      '${activity['name'] ?? activity['title'] ?? state.mapPlaces[activity['poi_id']]?.name ?? 'Điểm dừng chưa tải tên'}',
                                  startTime:
                                      '${activity['start'] ?? activity['start_time'] ?? ''}',
                                  endTime:
                                      '${activity['end'] ?? activity['end_time'] ?? ''}',
                                  dwellMinutes: activity['dwell_min'] is num
                                      ? (activity['dwell_min'] as num).round()
                                      : activity['duration_min'] is num
                                      ? (activity['duration_min'] as num)
                                            .round()
                                      : null,
                                  category:
                                      activity['category']?.toString() ??
                                      activity['type']?.toString() ??
                                      state
                                          .mapPlaces[activity['poi_id']]
                                          ?.type ??
                                      '',
                                ),
                              PlanMetadata(
                                key: const Key('saved-plan-metadata'),
                                plan: savedPlan.plan,
                                padding: const EdgeInsets.only(top: 10),
                              ),
                            ],
                          ),
                        if (savedPlan == null && dayActivities.isEmpty)
                          const _EmptyActivities(),
                        if (savedPlan != null &&
                            onOpenManualMap != null &&
                            dayActivities.any(
                              (activity) => activity.poiId != null,
                            ))
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton.icon(
                              onPressed: onOpenManualMap,
                              icon: const Icon(Icons.map_outlined, size: 18),
                              label: const Text(
                                'Bản đồ các điểm thêm thủ công',
                              ),
                            ),
                          ),
                        if (dayActivities.isNotEmpty) ...[
                          if (savedPlan != null) const SizedBox(height: 10),
                          ...dayActivities.indexed.map(
                            (entry) => _ActivityTile(
                              activity: entry.$2,
                              index: entry.$1,
                              busy: state.isMutating,
                              onEdit: () =>
                                  _activityEditor(context, activity: entry.$2),
                              onDelete: () async {
                                if (!await _confirm(
                                  context,
                                  'Xóa hoạt động?',
                                  entry.$2.title,
                                )) {
                                  return;
                                }
                                try {
                                  await state.deleteActivity(entry.$2);
                                } catch (_) {
                                  if (context.mounted) {
                                    _error(context, state.errorMessage);
                                  }
                                }
                              },
                              onStatus: (status) => _runAction(
                                context,
                                () => state.setActivityStatus(entry.$2, status),
                              ),
                              onMoveUp: entry.$1 == 0
                                  ? null
                                  : () => _runAction(
                                      context,
                                      () => state.moveActivity(
                                        entry.$1,
                                        entry.$1 - 1,
                                      ),
                                    ),
                              onMoveDown: entry.$1 == dayActivities.length - 1
                                  ? null
                                  : () => _runAction(
                                      context,
                                      () => state.moveActivity(
                                        entry.$1,
                                        entry.$1 + 1,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          key: const Key('add-activity-button'),
                          onPressed: state.isMutating
                              ? null
                              : () => _activityEditor(context),
                          icon: const Icon(
                            Icons.add_location_alt_outlined,
                            size: 18,
                          ),
                          label: const Text('Thêm hoạt động thủ công'),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class PlanningScreen extends StatelessWidget {
  const PlanningScreen({
    super.key,
    required this.state,
    this.groupApi,
    this.startWithPrompt = false,
  });
  final AppState state;
  final ApiClient? groupApi;
  final bool startWithPrompt;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        groupApi == null ? 'Lập lịch chuyến đi' : 'Lập lịch cho nhóm',
      ),
    ),
    body: AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final trip = state.activeTrip;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          children: [
            SurfaceCard(
              color: AppColors.sand,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trip?.title ?? 'Chuyến đi',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    groupApi == null
                        ? 'Xem các phương án và chọn lịch bạn muốn lưu.'
                        : 'Cả nhóm có thể xem và bình chọn. Trưởng nhóm chốt lịch sau khi thảo luận.',
                  ),
                  if (trip != null) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        StatusPill(
                          icon: Icons.calendar_today_outlined,
                          label: '${state.tripDates.length} ngày',
                          background: AppColors.surface,
                          foreground: AppColors.primaryDark,
                        ),
                        StatusPill(
                          icon: Icons.people_outline,
                          label: '${trip.travelers} người',
                          background: AppColors.surface,
                          foreground: AppColors.primaryDark,
                        ),
                        StatusPill(
                          icon: Icons.payments_outlined,
                          label: moneyVnd(trip.budgetVnd),
                          background: AppColors.surface,
                          foreground: AppColors.primaryDark,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (groupApi == null)
              SurfaceCard(
                padding: EdgeInsets.zero,
                child: GroupedActionRow(
                  key: const Key('planning-preferences-button'),
                  icon: Icons.tune_rounded,
                  iconBackground: AppColors.sand,
                  iconColor: AppColors.primary,
                  title: 'Sở thích du lịch',
                  onTap: state.isPlanning
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => Scaffold(
                              appBar: AppBar(
                                title: const Text('Sở thích du lịch'),
                              ),
                              body: AnimatedBuilder(
                                animation: state,
                                builder: (_, _) => ProfileScreen(
                                  state: state,
                                  showHeader: false,
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            const SizedBox(height: 8),
            _PlanningPanel(
              state: state,
              groupApi: groupApi,
              startWithPrompt: startWithPrompt,
            ),
          ],
        );
      },
    ),
  );
}

class _PlanningPanel extends StatefulWidget {
  const _PlanningPanel({
    required this.state,
    this.groupApi,
    required this.startWithPrompt,
  });
  final AppState state;
  final ApiClient? groupApi;
  final bool startWithPrompt;

  @override
  State<_PlanningPanel> createState() => _PlanningPanelState();
}

class _PlanningPanelState extends State<_PlanningPanel> {
  AppState get state => widget.state;
  final _placeNames = <String, Future<PoiItem?>>{};

  @override
  void initState() {
    super.initState();
    if (widget.startWithPrompt) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _interpret(context);
      });
    }
  }

  Future<PoiItem?> _resolvePlace(String id) =>
      _placeNames.putIfAbsent(id, () async {
        try {
          return await state.repository.getPoiDetails(id);
        } catch (_) {
          return null;
        }
      });

  void _previewPlan(PlanAlternative plan) {
    final trip = state.activeTrip;
    if (trip == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => PlannedRouteMap(
          plan: plan,
          tripId: trip.id,
          repository: state.repository,
          resolvePlace: _resolvePlace,
          title: 'Dự kiến · Phương án ${plan.rank}',
          isDraft: true,
          onBack: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  Future<void> _pickHotel() async {
    final tripId = state.activeTrip?.id;
    final hotel = await showModalBottomSheet<PoiItem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => HotelPicker(repository: state.repository),
    );
    if (!mounted || hotel == null || state.activeTrip?.id != tripId) return;
    _placeNames[hotel.id] = Future.value(hotel);
    await _saveHotel(hotel.id);
  }

  Future<void> _saveHotel(String? poiId) async {
    try {
      await state.setPlanningHotel(poiId);
    } catch (_) {
      // AppState exposes the save error in this panel.
    }
  }

  Future<void> _interpret(BuildContext context) async {
    final tripId = state.activeTrip?.id;
    if (tripId == null) return;
    var draft = '';
    final text = await showDialog<String>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text('Nhập mong muốn cho chuyến đi'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'App đã có thông tin chuyến đi. Hãy thêm nơi muốn ghé, nơi cần tránh hoặc sở thích. Đoạn bạn nhập được gửi cho nhà cung cấp AI để đọc yêu cầu.',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('planning-ai-prompt'),
                onChanged: (value) =>
                    setDialogState(() => draft = value.trim()),
                minLines: 3,
                maxLines: 6,
                maxLength: 4000,
                decoration: const InputDecoration(
                  labelText: 'Mong muốn của bạn',
                  hintText: 'Ví dụ: Muốn ghé Bảo tàng Chăm, tránh Chợ Hàn và ưu tiên ăn mì Quảng.',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              key: const Key('submit-planning-ai-prompt'),
              onPressed: draft.length < 3
                  ? null
                  : () {
                      FocusScope.of(dialogContext).unfocus();
                      Navigator.pop(dialogContext, draft);
                    },
              child: const Text('Xác nhận'),
            ),
          ],
        ),
      ),
    );
    if (text == null || !context.mounted || state.activeTrip?.id != tripId) {
      return;
    }
    await state.interpretPlanningRequest(text);
    if (context.mounted && state.activeTrip?.id == tripId) {
      await ItineraryScreen._reviewProposal(
        context,
        state,
        group: widget.groupApi != null,
      );
    }
  }

  Future<void> _showHistory(BuildContext context) async {
    await state.loadItineraryHistory();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: 0.72,
        child: ListView(
          key: const Key('itinerary-version-history'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Text(
              'Lịch đã lưu',
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            if (state.itineraryVersions.isEmpty)
              const Text('Chưa có lịch đã lưu.'),
            ...state.itineraryVersions.map(
              (version) => Card(
                child: ListTile(
                  title: Text('Lịch ${version.ordinal}'),
                  subtitle: Text(
                    MaterialLocalizations.of(sheetContext)
                        .formatShortDate(version.createdAt.toLocal()),
                  ),
                  trailing: version.active
                      ? const Chip(label: Text('Đang dùng'))
                      : TextButton(
                          onPressed: state.isPlanning
                              ? null
                              : () async {
                                  await state.activateItineraryVersion(version);
                                  if (sheetContext.mounted) {
                                    Navigator.pop(sheetContext);
                                  }
                                },
                          child: const Text('Dùng lại'),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final basePoiId = state.activeTrip?.basePoiId;
    final areas = state.activeTrip?.areas ?? const <String>[];
    final busy = state.isPlanning || state.isInterpreting || state.isMutating;
    final live = state.demoSource == DemoSource.live;
    final stale = state.demoSource == DemoSource.stale;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!state.isDemoManagement) ...[
          FilledButton(
            key: const Key('request-plan-button'),
            onPressed: busy
                ? null
                : () => state.requestPlan(group: widget.groupApi != null),
            child: Text(
              state.isPlanning
                  ? 'Đang lập phương án…'
                  : widget.groupApi == null
                  ? 'Lập từ thông tin đã lưu'
                  : 'Tạo phương án để nhóm xem',
            ),
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            key: const Key('request-ai-interpretation'),
            onPressed: busy ? null : () => _interpret(context),
            icon: const Icon(Icons.chat_bubble_outline),
            label: Text(
              state.isInterpreting
                  ? 'AI đang đọc yêu cầu…'
                  : 'Nhập mong muốn với AI',
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (!state.isDemoManagement && state.activeTrip != null) ...[
          SurfaceCard(
            padding: EdgeInsets.zero,
            child: InkWell(
              key: const Key('planning-hotel-button'),
              onTap: busy ? null : _pickHotel,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const IconBadge(
                      icon: Icons.hotel_rounded,
                      background: AppColors.tertiarySoft,
                      foreground: AppColors.tertiary,
                      size: 40,
                      iconSize: 20,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Nơi lưu trú',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontSize: 15),
                          ),
                          const SizedBox(height: 2),
                          if (basePoiId == null)
                            Text(
                              'Chọn khách sạn làm điểm xuất phát (tùy chọn)',
                              style: Theme.of(context).textTheme.bodySmall,
                            )
                          else
                            FutureBuilder<PoiItem?>(
                              key: ValueKey(basePoiId),
                              future: _resolvePlace(basePoiId),
                              builder: (_, snapshot) => Text(
                                snapshot.data?.name ?? 'Đã chọn nơi lưu trú',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (basePoiId == null)
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.subtle,
                        size: 20,
                      )
                    else
                      IconButton(
                        key: const Key('planning-clear-hotel-button'),
                        tooltip: 'Bỏ nơi lưu trú',
                        onPressed: busy ? null : () => _saveHotel(null),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SurfaceCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const IconBadge(
                      icon: Icons.map_outlined,
                      background: AppColors.sand,
                      foreground: AppColors.primary,
                      size: 30,
                      iconSize: 16,
                      radius: 8,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Khu vực muốn đi',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontSize: 14.5),
                          ),
                          Text(
                            areas.isEmpty
                                ? 'Đang tìm ở mọi khu vực.'
                                : 'Chỉ tìm điểm ghé trong khu vực đã chọn.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    for (final area in planningAreaLabels.entries)
                      FilterChip(
                        key: Key('planning-area-${area.key}'),
                        label: Text(area.value),
                        selected: areas.contains(area.key),
                        onSelected: busy
                            ? null
                            : (selected) async {
                                final next = areas.toSet();
                                if (selected) {
                                  next.add(area.key);
                                } else {
                                  next.remove(area.key);
                                }
                                try {
                                  await state.setPlanningAreas(next.toList());
                                } catch (_) {
                                  // The panel displays the error recorded by AppState.
                                }
                              },
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
        if (stale || state.isDemoManagement)
          SurfaceCard(
            key: const Key('source-status-banner'),
            color: stale ? const Color(0xFFFFF1E3) : AppColors.surfaceLow,
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  stale ? Icons.cloud_off_outlined : Icons.info_outline,
                  color: stale ? AppColors.warning : AppColors.primary,
                  size: 20,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    stale
                        ? 'Mất kết nối. Bạn vẫn có thể xem các lịch gợi ý trước đó.'
                        : 'Bạn đang xem lịch mẫu. Đăng nhập để lập và lưu lịch riêng.',
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 9),
        if (state.errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              state.errorMessage!,
              key: const Key('planning-action-error'),
              style: const TextStyle(color: AppColors.error),
            ),
          ),
        if (state.aiMessage != null) ...[
          const SizedBox(height: 6),
          Text(
            state.aiMessage!,
            key: const Key('planning-ai-message'),
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
        if (state.aiProposal case final proposal?) ...[
          const SizedBox(height: 8),
          SurfaceCard(
            key: const Key('planning-ai-proposal'),
            color: AppColors.surfaceLow,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Yêu cầu của bạn',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Kiểm tra ngân sách, thời gian và địa điểm trước khi dùng để lập lịch.',
                ),
                if (proposal.unresolved.isNotEmpty)
                  Text(
                    'Cần kiểm tra: ${proposal.unresolved.join(', ')}',
                    style: const TextStyle(color: AppColors.warning),
                  ),
                if (proposal.placeResolutions.isNotEmpty)
                  Text(
                    '${proposal.placeResolutions.length} tên địa điểm cần bạn chọn hoặc bỏ trong bước kiểm tra.',
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: state.skipAiProposal,
                      child: const Text('Bỏ yêu cầu'),
                    ),
                    FilledButton(
                      key: const Key('confirm-ai-proposal'),
                      onPressed: busy
                          ? null
                          : () => ItineraryScreen._reviewProposal(
                              context,
                              state,
                              group: widget.groupApi != null,
                            ),
                      child: const Text('Rà soát yêu cầu'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (state.acceptance != null) ...[
          FilledButton.tonalIcon(
            key: const Key('view-accepted-itinerary'),
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Đã lưu · Xem lịch trình'),
          ),
          const SizedBox(height: 12),
        ],
        if (state.planAlternatives.isNotEmpty) ...[
          Text('Lịch gợi ý', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
        ],
        ...state.planAlternatives.map(
          (plan) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _AlternativeCard(
              plan: plan,
              selected: state.activeAlternative?.id == plan.id,
              accepted:
                  state.activeAlternative?.id == plan.id &&
                  state.acceptance != null,
              isLive: live,
              busy: busy || state.isDemoManagement || stale,
              previewOnly: state.isDemoManagement,
              resolvePlace: _resolvePlace,
              onSelect: () async {
                if (widget.groupApi != null &&
                    !await _confirm(
                      context,
                      'Chốt lịch cho cả nhóm?',
                      'Mọi thành viên sẽ thấy lịch đã chốt và nhận cập nhật trong trò chuyện.',
                      destructive: false,
                    )) {
                  return;
                }
                if (context.mounted && state.planAlternatives.contains(plan)) {
                  await state.acceptAlternative(plan);
                }
              },
              onKeepPlace: (id, name) async {
                final keep = await _confirm(
                  context,
                  'Giữ $name trong yêu cầu?',
                  'Điểm này không hợp với sở thích đã lưu. Lịch gợi ý sẽ được tính lại cho lần này.',
                  destructive: false,
                );
                if (keep &&
                    context.mounted &&
                    state.planAlternatives.contains(plan)) {
                  await state.retryWithMustVisits([id]);
                }
              },
              onPreview: state.activeTrip == null
                  ? null
                  : () => _previewPlan(plan),
            ),
          ),
        ),
        if (state.activeAlternative != null) ...[
          TextButton.icon(
            key: const Key('explain-active-plan'),
            onPressed: state.isExplaining
                ? null
                : () => state.explainPlan(state.activeAlternative!),
            icon: const Icon(Icons.info_outline),
            label: Text(
              state.isExplaining
                  ? 'Đang giải thích…'
                  : 'Giải thích lịch bằng AI',
            ),
          ),
          if (state.planExplanation case final explanation?)
            SurfaceCard(
              key: const Key('plan-explanation'),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(explanation.summary.replaceAll('**', '')),
                  ...explanation.reasons.map(
                    (reason) => Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        (reason['text']?.toString() ?? '').replaceAll('**', ''),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (state.itineraryVersions.isNotEmpty ||
            (live && state.acceptance != null)) ...[
          const SizedBox(height: 2),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('open-version-history'),
                onPressed: state.isPlanning
                    ? null
                    : () => _showHistory(context),
                icon: const Icon(Icons.history_rounded, size: 18),
                label: const Text('Lịch sử'),
              ),
              OutlinedButton.icon(
                key: const Key('request-replan-button'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppColors.sand,
                  foregroundColor: AppColors.primaryDark,
                  side: const BorderSide(color: AppColors.primary),
                ),
                onPressed:
                    busy || !state.itineraryVersions.any((item) => item.active)
                    ? null
                    : () async {
                        final api = widget.groupApi;
                        final trip = state.activeTrip;
                        if (api != null && trip != null) {
                          await Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => GroupReplanScreen(
                                state: state,
                                api: api,
                                trip: trip,
                              ),
                            ),
                          );
                        } else if (trip != null) {
                          final input = await showDialog<PersonalReplanInput>(
                            context: context,
                            builder: (_) => PersonalReplanEditor(trip: trip),
                          );
                          if (input != null &&
                              context.mounted &&
                              state.activeTrip?.id == trip.id) {
                            await state.requestReplan(
                              remainingFrom: input.remainingFrom,
                              currentLocation: input.currentLocation,
                            );
                          }
                        }
                      },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  widget.groupApi == null
                      ? 'Lập lại phần còn lại'
                      : 'Đổi kế hoạch',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _AlternativeCard extends StatelessWidget {
  const _AlternativeCard({
    required this.plan,
    required this.selected,
    required this.accepted,
    required this.isLive,
    required this.busy,
    required this.onSelect,
    required this.resolvePlace,
    this.onKeepPlace,
    this.onPreview,
    this.previewOnly = false,
  });

  final PlanAlternative plan;
  final bool selected;
  final bool accepted;
  final bool isLive;
  final bool busy;
  final VoidCallback onSelect;
  final void Function(String id, String name)? onKeepPlace;
  final Future<PoiItem?> Function(String) resolvePlace;
  final VoidCallback? onPreview;
  final bool previewOnly;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final profileTitle = switch (plan.profile) {
      'savings' || 'budget' || 'economy' || 'Tiết kiệm' => 'Tiết kiệm',
      'balanced' || 'Cân bằng' => 'Cân bằng',
      'experience' || 'Trải nghiệm' => 'Trải nghiệm',
      'fast' || 'Nhiều điểm' => 'Đi được nhiều điểm',
      'relaxed' || 'relax' || 'Thư thả' => 'Thư thả',
      'family' => 'Phù hợp gia đình',
      _ => 'Phương án lịch trình',
    };
    final profileIcon = switch (profileTitle) {
      'Tiết kiệm' => Icons.savings_outlined,
      'Trải nghiệm' => Icons.explore_outlined,
      'Phù hợp gia đình' => Icons.groups_outlined,
      _ => Icons.route_outlined,
    };
    return SurfaceCard(
      key: Key('alternative-${plan.id}'),
      elevated: true,
      radius: 18,
      borderColor: accepted
          ? AppColors.success
          : selected
          ? AppColors.primary
          : AppColors.outline,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: profileIcon,
                background: AppColors.sand,
                foreground: AppColors.primary,
                size: 36,
                iconSize: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  profileTitle,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (accepted)
                const StatusPill(
                  icon: Icons.check_circle_rounded,
                  label: 'Đã lưu',
                  background: AppColors.successSoft,
                  foreground: AppColors.success,
                )
              else if (selected)
                const StatusPill(
                  label: 'Đang chọn',
                  background: AppColors.sand,
                  foreground: AppColors.primaryDark,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StatusPill(
                icon: Icons.place_outlined,
                label: '${plan.activities.length} điểm',
                background: AppColors.surfaceLow,
                foreground: AppColors.muted,
              ),
              StatusPill(
                icon: Icons.route_outlined,
                label: '${plan.totalKm.toStringAsFixed(1)} km',
                background: AppColors.surfaceLow,
                foreground: AppColors.muted,
              ),
              StatusPill(
                icon: Icons.payments_outlined,
                label: 'Dự kiến ${moneyVnd(plan.totalCost)}',
                background: AppColors.sand,
                foreground: AppColors.primaryDark,
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final day in plan.daysInPlan) ...[
            if (plan.daysInPlan.length > 1 || day > 1)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 6),
                child: Text(
                  'Ngày $day',
                  style: text.labelLarge?.copyWith(color: AppColors.primary),
                ),
              ),
            for (final activity in plan.activitiesForDay(day))
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 48,
                      child: Text(
                        '${activity['start'] ?? activity['start_time'] ?? ''}',
                        style: AppTheme.numeric(
                          text.labelMedium?.copyWith(color: AppColors.primary),
                        ),
                      ),
                    ),
                    Expanded(
                      child: FutureBuilder<PoiItem?>(
                        future:
                            activity['name'] != null ||
                                activity['title'] != null
                            ? null
                            : resolvePlace(
                                activity['poi_id']?.toString() ?? '',
                              ),
                        builder: (_, snapshot) => Text(
                          '${activity['name'] ?? activity['title'] ?? snapshot.data?.name ?? (snapshot.connectionState == ConnectionState.waiting ? 'Đang tải địa điểm…' : 'Chưa tải được tên địa điểm')}',
                          style: text.bodyMedium?.copyWith(
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          PlanMetadata(plan: plan, padding: const EdgeInsets.only(top: 6)),
          for (final conflict in plan.mustVisitConflicts)
            if (conflict['poi_id'] case final String id)
              if (!plan.mustVisitOverride.contains(id))
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.warningSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${conflict['name'] ?? 'Điểm muốn ghé'} · ${switch (conflict['rule']) {
                          'allergy' => 'Vướng yêu cầu về dị ứng',
                          'accessibility' => 'Không phù hợp nhu cầu tiếp cận',
                          _ => 'Trùng sở thích cần tránh',
                        }}',
                        style: text.bodySmall?.copyWith(color: AppColors.ink),
                      ),
                      if (conflict['can_override'] == true &&
                          onKeepPlace != null &&
                          !previewOnly)
                        TextButton(
                          key: Key('keep-place-${plan.id}-$id'),
                          onPressed: busy
                              ? null
                              : () => onKeepPlace!(
                                  id,
                                  conflict['name']?.toString() ?? 'điểm này',
                                ),
                          child: const Text('Giữ điểm này'),
                        ),
                    ],
                  ),
                ),
          const SizedBox(height: 8),
          if (onPreview != null && plan.activities.isNotEmpty)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: Key('preview-plan-${plan.id}'),
                onPressed: onPreview,
                icon: const Icon(Icons.route_outlined, size: 18),
                label: const Text('Xem lộ trình dự kiến'),
              ),
            ),
          if (accepted)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Đã lưu vào lịch trình',
                style: text.labelMedium?.copyWith(color: AppColors.success),
              ),
            )
          else if (isLive && !previewOnly && plan.gatePassed) ...[
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                key: Key('accept-plan-${plan.id}'),
                onPressed: busy ? null : onSelect,
                child: const Text('Chọn lịch này'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NoTrip extends StatelessWidget {
  const _NoTrip({required this.state, required this.onCreate});
  final AppState state;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.luggage_outlined,
            color: AppColors.primary,
            size: 54,
          ),
          const SizedBox(height: 16),
          Text(
            'Chưa có chuyến đi',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 6),
          Text(
            state.trips.isEmpty
                ? 'Tạo chuyến Đà Nẵng, sau đó tự thêm hoạt động theo từng ngày.'
                : 'Chọn một chuyến có sẵn để tiếp tục quản lý.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            key: const Key('empty-create-trip-button'),
            onPressed: onCreate,
            icon: const Icon(Icons.add_rounded),
            label: Text(
              state.trips.isEmpty ? 'Tạo chuyến đầu tiên' : 'Tạo chuyến mới',
            ),
          ),
          if (state.trips.isNotEmpty) ...[
            const SizedBox(height: 12),
            ...state.trips.map(
              (trip) => ListTile(
                title: Text(trip.title),
                subtitle: Text(
                  '${_shortDate(trip.startDate)} → ${_shortDate(trip.endDate)}',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => state.selectTrip(trip),
              ),
            ),
          ],
          if (state.archivedTrips.isNotEmpty ||
              state.deletedTrips.isNotEmpty) ...[
            const SizedBox(height: 8),
            TripArchiveButton(state: state),
          ],
        ],
      ),
    ),
  );
}

class TripArchiveButton extends StatelessWidget {
  const TripArchiveButton({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    icon: const Icon(Icons.inventory_2_outlined),
    label: Text(
      'Đã lưu trữ / đã xóa (${state.archivedTrips.length + state.deletedTrips.length})',
    ),
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(
              'Khôi phục chuyến đi',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            for (final trip in [...state.archivedTrips, ...state.deletedTrips])
              ListTile(
                title: Text(trip.title),
                subtitle: Text(
                  state.deletedTrips.any((item) => item.id == trip.id)
                      ? 'Trong thùng rác'
                      : 'Đã lưu trữ',
                ),
                trailing: TextButton(
                  onPressed: state.isMutating
                      ? null
                      : () async {
                          try {
                            await state.restoreTrip(trip);
                            if (sheetContext.mounted) {
                              Navigator.pop(sheetContext);
                            }
                          } catch (_) {
                            if (sheetContext.mounted) {
                              _error(sheetContext, state.errorMessage);
                            }
                          }
                        },
                  child: const Text('Khôi phục'),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _DaySelector extends StatelessWidget {
  const _DaySelector({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (var index = 0; index < state.tripDates.length; index++) ...[
          if (index > 0) const SizedBox(width: 8),
          Builder(
            builder: (context) {
              final date = state.tripDates[index];
              final selected =
                  state.selectedTripDate != null &&
                  DateUtils.isSameDay(state.selectedTripDate, date);
              return ChoiceChip(
                selected: selected,
                showCheckmark: false,
                selectedColor: AppColors.sand,
                backgroundColor: AppColors.surface,
                side: BorderSide(
                  color: selected ? AppColors.primary : AppColors.outlineStrong,
                ),
                labelStyle: AppTheme.numeric(
                  TextStyle(
                    fontFamily: 'Be Vietnam Pro',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? AppColors.primaryDark : AppColors.ink,
                  ),
                ),
                label: Text('Ngày ${index + 1} · ${_shortDate(date)}'),
                onSelected: (_) => state.selectTripDate(date),
              );
            },
          ),
        ],
      ],
    ),
  );
}

class _PlannedStopTimelineRow extends StatelessWidget {
  const _PlannedStopTimelineRow({
    required this.index,
    required this.isLast,
    required this.name,
    required this.startTime,
    this.endTime = '',
    this.dwellMinutes,
    this.category = '',
  });

  final int index;
  final bool isLast;
  final String name;
  final String startTime;
  final String endTime;
  final int? dwellMinutes;
  final String category;

  (Color, Color, IconData) _categoryVisual() {
    final c = category.toLowerCase();
    if (c.contains('food') ||
        c.contains('dining') ||
        c.contains('restaurant') ||
        c.contains('cafe') ||
        c.contains('coffee') ||
        c.contains('eat')) {
      return (
        AppColors.secondarySoft,
        AppColors.secondary,
        Icons.restaurant_rounded,
      );
    }
    if (c.contains('beach') ||
        c.contains('nature') ||
        c.contains('park') ||
        c.contains('scenic')) {
      return (
        AppColors.tertiarySoft,
        AppColors.tertiary,
        Icons.landscape_rounded,
      );
    }
    if (c.contains('market') || c.contains('shop')) {
      return (
        AppColors.warningSoft,
        AppColors.warning,
        Icons.storefront_rounded,
      );
    }
    if (c.contains('museum') ||
        c.contains('culture') ||
        c.contains('temple') ||
        c.contains('pagoda')) {
      return (
        const Color(0xFFF3E8FF),
        const Color(0xFF7E22CE),
        Icons.account_balance_rounded,
      );
    }
    return (AppColors.sand, AppColors.primary, Icons.place_rounded);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final (badgeBg, badgeFg, catIcon) = _categoryVisual();
    final timeLabel = endTime.isNotEmpty && startTime.isNotEmpty
        ? '$startTime – $endTime'
        : startTime;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: badgeFg,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${index + 1}',
                    style: AppTheme.numeric(
                      const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.outlineStrong,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 4 : 10),
              child: SurfaceCard(
                elevated: true,
                radius: 16,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (timeLabel.isNotEmpty || dwellMinutes != null) ...[
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (timeLabel.isNotEmpty)
                                  Text(
                                    timeLabel,
                                    style: AppTheme.numeric(
                                      text.labelMedium?.copyWith(
                                        color: badgeFg,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                if (dwellMinutes != null && dwellMinutes! > 0)
                                  Text(
                                    '· dừng $dwellMinutes phút',
                                    style: AppTheme.numeric(text.bodySmall),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                          ],
                          Text(
                            name,
                            style: text.titleSmall?.copyWith(
                              fontSize: 15,
                              color: AppColors.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconBadge(
                      icon: catIcon,
                      background: badgeBg,
                      foreground: badgeFg,
                      size: 36,
                      iconSize: 18,
                      radius: 11,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyActivities extends StatelessWidget {
  const _EmptyActivities();

  @override
  Widget build(BuildContext context) => SurfaceCard(
    color: AppColors.surfaceLow,
    padding: const EdgeInsets.all(18),
    child: Row(
      children: [
        const IconBadge(
          icon: Icons.edit_calendar_rounded,
          background: AppColors.surface,
          foreground: AppColors.primary,
          size: 42,
          iconSize: 21,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            'Chưa có hoạt động trong ngày này. Thêm địa điểm hoặc lập lịch để bắt đầu.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    ),
  );
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({
    required this.activity,
    required this.index,
    required this.busy,
    required this.onEdit,
    required this.onDelete,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onStatus,
  });

  final ActivityItem activity;
  final int index;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final ValueChanged<String> onStatus;

  (Color, Color) _catColors(String category) => switch (category) {
    'food' => (AppColors.secondarySoft, AppColors.secondary),
    'transport' => (AppColors.tertiarySoft, AppColors.tertiary),
    'ticket' => (const Color(0xFFF3E8FF), const Color(0xFF7E22CE)),
    _ => (AppColors.sand, AppColors.primary),
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final (catBg, catFg) = _catColors(activity.category);
    final (statusBg, statusFg, statusIcon) = switch (activity.progressState) {
      'completed' => (
        AppColors.successSoft,
        AppColors.success,
        Icons.check_circle_rounded,
      ),
      'skipped' => (
        AppColors.surfaceLow,
        AppColors.subtle,
        Icons.cancel_outlined,
      ),
      _ => (AppColors.sand, AppColors.primaryDark, Icons.schedule_rounded),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SurfaceCard(
        elevated: true,
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconBadge(
                  icon: _activityIcon(activity.category),
                  background: catBg,
                  foreground: catFg,
                  size: 40,
                  iconSize: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_clock(activity.startAt)} – ${_clock(activity.endAt)}',
                        style: AppTheme.numeric(
                          text.labelMedium?.copyWith(
                            color: catFg,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        activity.title,
                        style: text.titleSmall?.copyWith(fontSize: 15),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Tùy chọn hoạt động',
                  enabled: !busy,
                  onSelected: (action) {
                    switch (action) {
                      case 'edit':
                        onEdit();
                      case 'delete':
                        onDelete();
                      case 'up':
                        onMoveUp?.call();
                      case 'down':
                        onMoveDown?.call();
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Sửa hoạt động'),
                    ),
                    PopupMenuItem(
                      value: 'up',
                      enabled: onMoveUp != null,
                      child: const Text('Đưa lên'),
                    ),
                    PopupMenuItem(
                      value: 'down',
                      enabled: onMoveDown != null,
                      child: const Text('Đưa xuống'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Xóa hoạt động'),
                    ),
                  ],
                ),
              ],
            ),
            if (activity.notes.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLow,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(activity.notes, style: text.bodySmall),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Chi phí dự kiến: ${moneyVnd(activity.estimatedCostVnd)}',
                  style: AppTheme.numeric(text.bodySmall),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Đổi trạng thái',
                  enabled: !busy,
                  initialValue: activity.progressState,
                  onSelected: onStatus,
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'planned',
                      child: Text('Đã lên kế hoạch'),
                    ),
                    PopupMenuItem(
                      value: 'completed',
                      child: Text('Đã hoàn thành'),
                    ),
                    PopupMenuItem(value: 'skipped', child: Text('Đã bỏ qua')),
                  ],
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 36),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(statusIcon, size: 15, color: statusFg),
                        const SizedBox(width: 6),
                        Text(
                          switch (activity.progressState) {
                            'completed' => 'Đã hoàn thành',
                            'skipped' => 'Đã bỏ qua',
                            _ => 'Đã lên kế hoạch',
                          },
                          style: TextStyle(
                            color: statusFg,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.expand_more_rounded,
                          size: 16,
                          color: statusFg,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

IconData _activityIcon(String category) => switch (category) {
  'food' => Icons.restaurant_rounded,
  'transport' => Icons.directions_bike_rounded,
  'ticket' => Icons.local_activity_rounded,
  _ => Icons.place_rounded,
};

class TripEditor extends StatefulWidget {
  const TripEditor({super.key, this.trip});
  final Trip? trip;

  @override
  State<TripEditor> createState() => _TripEditorState();
}

class _TripEditorState extends State<TripEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _budget;
  late final TextEditingController _travelers;
  late final TextEditingController _dayStart;
  late final TextEditingController _dayEnd;
  late DateTime _start;
  late int _days;
  late String _transport;
  double? _outdoorBias;

  @override
  void initState() {
    super.initState();
    final trip = widget.trip;
    _title = TextEditingController(text: trip?.title ?? 'Cuối tuần ở Đà Nẵng');
    _budget = TextEditingController(text: '${trip?.budgetVnd ?? 3000000}');
    _travelers = TextEditingController(text: '${trip?.travelers ?? 2}');
    _dayStart = TextEditingController(
      text: trip?.dayStart.substring(0, 5) ?? '07:00',
    );
    _dayEnd = TextEditingController(
      text: trip?.dayEnd.substring(0, 5) ?? '21:00',
    );
    final now = DateTime.now();
    _start =
        trip?.startDate ??
        DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    _days = trip == null
        ? 2
        : trip.endDate.difference(trip.startDate).inDays + 1;
    _transport = trip?.transport ?? 'motorbike';
    _outdoorBias = trip?.outdoorBias;
  }

  @override
  void dispose() {
    _title.dispose();
    _budget.dispose();
    _travelers.dispose();
    _dayStart.dispose();
    _dayEnd.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, {
      'title': _title.text.trim(),
      'start_date': isoDate(_start),
      'end_date': isoDate(_start.add(Duration(days: _days - 1))),
      'day_start': '${_dayStart.text.trim()}:00',
      'day_end': '${_dayEnd.text.trim()}:00',
      'travelers': int.parse(_travelers.text),
      'budget_vnd': int.parse(_budget.text),
      'transport': _transport,
      if (_outdoorBias != null)
        'preference_overrides': {
          ...?widget.trip?.preferenceOverrides,
          'outdoor_bias': _outdoorBias!,
        },
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.trip == null ? 'Tạo chuyến đi' : 'Sửa chuyến đi'),
    ),
    bottomNavigationBar: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        minimum: const EdgeInsets.all(16),
        child: FilledButton(
          key: const Key('save-trip-button'),
          onPressed: _save,
          child: Text(widget.trip == null ? 'Tạo chuyến đi' : 'Lưu thay đổi'),
        ),
      ),
    ),
    body: Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Thông tin chuyến đi',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              const Text(
                'Điểm đến: Đà Nẵng. Bạn có thể tự thêm hoạt động hoặc lập lịch sau khi tạo.',
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('trip-title-field'),
                controller: _title,
                maxLength: 160,
                decoration: const InputDecoration(labelText: 'Tên chuyến đi'),
                validator: _required,
              ),
              const SizedBox(height: 10),
              InkWell(
                key: const Key('trip-start-date-field'),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _start,
                    firstDate: DateTime(2024),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) setState(() => _start = picked);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Ngày bắt đầu'),
                  child: Text(_shortDate(_start)),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                isExpanded: true,
                key: const Key('trip-duration-field'),
                initialValue: _days,
                decoration: const InputDecoration(labelText: 'Số ngày'),
                items: List.generate(
                  14,
                  (i) => DropdownMenuItem(
                    value: i + 1,
                    child: Text('${i + 1} ngày'),
                  ),
                ),
                onChanged: (value) => setState(() => _days = value!),
              ),
              const SizedBox(height: 24),
              Text(
                'Người đi và ngân sách',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('trip-travelers-field'),
                controller: _travelers,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Số người'),
                validator: (value) {
                  final count = int.tryParse(value?.trim() ?? '');
                  return count != null && count >= 1 && count <= 20
                      ? null
                      : 'Nhập từ 1 đến 20 người';
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('trip-budget-field'),
                controller: _budget,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Ngân sách (VND)',
                  helperText: 'Tổng chi phí dự kiến cho chuyến đi',
                ),
                validator: _nonNegative,
              ),
              const SizedBox(height: 24),
              Text(
                'Di chuyển và giờ hoạt động',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: const Key('trip-transport-field'),
                initialValue: _transport,
                decoration: const InputDecoration(labelText: 'Di chuyển'),
                items: [
                  const DropdownMenuItem(
                    value: 'motorbike',
                    child: Text('Xe máy'),
                  ),
                  const DropdownMenuItem(value: 'car', child: Text('Ô tô')),
                  const DropdownMenuItem(
                    value: 'walking',
                    child: Text('Đi bộ'),
                  ),
                  const DropdownMenuItem(
                    value: 'mixed',
                    child: Text('Kết hợp phương tiện'),
                  ),
                  const DropdownMenuItem(value: 'taxi', child: Text('Taxi')),
                  const DropdownMenuItem(
                    value: 'bicycle',
                    child: Text('Xe đạp'),
                  ),
                  if (![
                    'motorbike',
                    'car',
                    'walking',
                    'mixed',
                    'taxi',
                    'bicycle',
                  ].contains(_transport))
                    DropdownMenuItem(
                      value: _transport,
                      child: const Text('Phương tiện đã lưu'),
                    ),
                ],
                onChanged: (value) => setState(() => _transport = value!),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('trip-day-start-field'),
                controller: _dayStart,
                keyboardType: TextInputType.datetime,
                decoration: const InputDecoration(
                  labelText: 'Bắt đầu mỗi ngày',
                  hintText: '07:00',
                ),
                validator: _validTime,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('trip-day-end-field'),
                controller: _dayEnd,
                keyboardType: TextInputType.datetime,
                decoration: const InputDecoration(
                  labelText: 'Kết thúc mỗi ngày',
                  hintText: '21:00',
                ),
                validator: (value) {
                  final error = _validTime(value);
                  if (error != null) return error;
                  if (_validTime(_dayStart.text) == null &&
                      value!.trim().compareTo(_dayStart.text.trim()) <= 0) {
                    return 'Giờ kết thúc phải sau giờ bắt đầu';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<double>(
                key: const Key('trip-outdoor-bias-field'),
                isExpanded: true,
                initialValue: _outdoorBias?.sign ?? 0,
                decoration: const InputDecoration(
                  labelText: 'Ưu tiên không gian',
                ),
                items: const [
                  DropdownMenuItem(value: -1, child: Text('Ưu tiên trong nhà')),
                  DropdownMenuItem(value: 0, child: Text('Cân bằng')),
                  DropdownMenuItem(value: 1, child: Text('Ưu tiên ngoài trời')),
                ],
                onChanged: (value) => setState(() => _outdoorBias = value),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  String? _validTime(String? value) =>
      RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(value?.trim() ?? '')
      ? null
      : 'Nhập giờ theo HH:MM (ví dụ 08:30)';
}

class ActivityEditor extends StatefulWidget {
  const ActivityEditor({super.key, required this.state, this.activity});
  final AppState state;
  final ActivityItem? activity;

  @override
  State<ActivityEditor> createState() => _ActivityEditorState();
}

class _ActivityEditorState extends State<ActivityEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late final TextEditingController _lat;
  late final TextEditingController _lon;
  late final TextEditingController _time;
  late final TextEditingController _duration;
  late final TextEditingController _cost;
  final _search = TextEditingController();
  String? _poiId;
  String _category = 'visit';
  List<PoiItem> _results = [];
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    final item = widget.activity;
    _title = TextEditingController(text: item?.title ?? '');
    _notes = TextEditingController(text: item?.notes ?? '');
    _lat = TextEditingController(text: '${item?.latitude ?? 16.0544}');
    _lon = TextEditingController(text: '${item?.longitude ?? 108.2022}');
    _time = TextEditingController(
      text: item == null ? '09:00' : _clock(item.startAt),
    );
    _duration = TextEditingController(
      text:
          '${item == null ? 60 : item.endAt.difference(item.startAt).inMinutes}',
    );
    _cost = TextEditingController(text: '${item?.estimatedCostVnd ?? 0}');
    _poiId = item?.poiId;
    _category = item?.category ?? 'visit';
  }

  @override
  void dispose() {
    for (final controller in [
      _title,
      _notes,
      _lat,
      _lon,
      _time,
      _duration,
      _cost,
      _search,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _findPoi() async {
    setState(() => _searching = true);
    try {
      _results = await widget.state.searchPois(_search.text.trim());
    } catch (_) {
      _results = [];
    }
    if (mounted) setState(() => _searching = false);
  }

  void _selectPoi(PoiItem poi) {
    setState(() {
      _poiId = poi.id;
      _title.text = poi.name;
      _lat.text = '${poi.latitude}';
      _lon.text = '${poi.longitude}';
      _results = [];
    });
  }

  Future<void> _showPoiDetails(PoiItem result) async {
    PoiItem place = result;
    try {
      place = await widget.state.getPoiDetails(result.id);
    } catch (_) {
      // Search result details remain usable when the detail request is offline.
    }
    if (!mounted) return;
    final selected = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  place.name,
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(poiTypeLabel(place.type)),
                const SizedBox(height: 12),
                _PoiEvidenceRow(
                  label: 'Giờ mở cửa',
                  value: place.openingHours.isEmpty
                      ? 'Chưa có dữ liệu'
                      : place.openingHours.join(', '),
                ),
                _PoiEvidenceRow(
                  label: 'Giá',
                  value: place.priceState == 'unknown'
                      ? 'Chưa có dữ liệu'
                      : (place.ticketNote ??
                            (place.fee == null
                                ? (place.priceLevel == null
                                      ? 'Có dữ liệu mức giá'
                                      : 'Mức giá ${place.priceLevel}')
                                : moneyVnd(place.fee!))),
                ),
                if (!place.verified)
                  const Text(
                    'Bạn nên kiểm tra lại giờ mở cửa và giá trước khi đi.',
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(sheetContext, true),
                    icon: const Icon(Icons.add_location_alt_outlined),
                    label: const Text('Thêm vào hoạt động'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (selected == true && mounted) _selectPoi(place);
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final parts = _time.text.split(':');
    final tripDate =
        widget.activity?.startAt ??
        widget.state.selectedTripDate ??
        widget.state.activeTrip!.startDate;
    final start = DateTime(
      tripDate.year,
      tripDate.month,
      tripDate.day,
      int.parse(parts[0]),
      int.parse(parts[1]),
    );
    final end = start.add(Duration(minutes: int.parse(_duration.text)));
    Navigator.pop(context, {
      'poi_id': _poiId,
      'title': _title.text.trim(),
      'notes': _notes.text.trim(),
      'latitude': double.parse(_lat.text),
      'longitude': double.parse(_lon.text),
      'start_at': start.toIso8601String(),
      'end_at': end.toIso8601String(),
      'category': _category,
      'estimated_cost_vnd': int.parse(_cost.text),
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      18,
      4,
      18,
      MediaQuery.viewInsetsOf(context).bottom + 18,
    ),
    child: SingleChildScrollView(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.activity == null ? 'Thêm hoạt động' : 'Sửa hoạt động',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            const Text(
              'Chọn địa điểm có sẵn để hiển thị trên tuyến bản đồ. Hoạt động riêng được lưu vào lịch trình.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('poi-search-field'),
                    controller: _search,
                    decoration: const InputDecoration(
                      labelText: 'Tìm địa điểm',
                      hintText: 'Cầu Rồng, biển, cà phê…',
                    ),
                    onSubmitted: (_) => _findPoi(),
                  ),
                ),
                const SizedBox(width: 7),
                IconButton.filledTonal(
                  key: const Key('search-poi-button'),
                  onPressed: _searching ? null : _findPoi,
                  icon: _searching
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.search_rounded),
                ),
              ],
            ),
            if (_results.isNotEmpty)
              Container(
                constraints: const BoxConstraints(maxHeight: 180),
                margin: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  border: Border.all(color: AppColors.outline),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _results.length,
                  itemBuilder: (_, index) {
                    final poi = _results[index];
                    return ListTile(
                      dense: true,
                      title: Text(poi.name),
                      subtitle: Text(
                        '${poiTypeLabel(poi.type)} · ${poi.verified ? 'Đã xác minh' : 'Chưa xác minh'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: 'Giờ mở cửa và giá',
                        icon: Icon(
                          poi.verified
                              ? Icons.verified_outlined
                              : Icons.info_outline,
                          size: 19,
                          color: poi.verified
                              ? AppColors.primary
                              : AppColors.warning,
                        ),
                        onPressed: () => _showPoiDetails(poi),
                      ),
                      onTap: () => _selectPoi(poi),
                    );
                  },
                ),
              ),
            const SizedBox(height: 10),
            TextFormField(
              key: const Key('activity-title-field'),
              controller: _title,
              decoration: const InputDecoration(labelText: 'Tên địa điểm'),
              validator: _required,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _lat,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Vĩ độ'),
                    validator: _coordinate,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _lon,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Kinh độ'),
                    validator: _coordinate,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _time,
                    decoration: const InputDecoration(
                      labelText: 'Bắt đầu',
                      hintText: '09:00',
                    ),
                    validator: _timeValidator,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _duration,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Số phút'),
                    validator: _positive,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _category,
                    decoration: const InputDecoration(labelText: 'Loại'),
                    items: const [
                      DropdownMenuItem(
                        value: 'visit',
                        child: Text('Tham quan'),
                      ),
                      DropdownMenuItem(value: 'food', child: Text('Ăn uống')),
                      DropdownMenuItem(
                        value: 'transport',
                        child: Text('Di chuyển'),
                      ),
                      DropdownMenuItem(value: 'ticket', child: Text('Vé')),
                    ],
                    onChanged: (value) => setState(() => _category = value!),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _cost,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Dự chi (VND)',
                    ),
                    validator: _nonNegative,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _notes,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Ghi chú'),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('save-activity-button'),
                onPressed: _save,
                child: const Text('Lưu hoạt động'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PoiEvidenceRow extends StatelessWidget {
  const _PoiEvidenceRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 104,
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(child: Text(value)),
      ],
    ),
  );
}

String? _required(String? value) =>
    value == null || value.trim().isEmpty ? 'Không được để trống' : null;
String? _positive(String? value) {
  final number = int.tryParse(value ?? '');
  return number == null || number < 1 ? 'Nhập số lớn hơn 0' : null;
}

String? _nonNegative(String? value) {
  final number = int.tryParse(value ?? '');
  return number == null || number < 0 ? 'Nhập số từ 0' : null;
}

String? _coordinate(String? value) =>
    double.tryParse(value ?? '') == null ? 'Tọa độ không hợp lệ' : null;
String? _timeValidator(String? value) {
  final match = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(value ?? '');
  return match ? null : 'Dùng HH:mm';
}

String _shortDate(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
String _clock(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

Future<bool> _confirm(
  BuildContext context,
  String title,
  String message, {
  bool destructive = true,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: AppColors.error,
                    foregroundColor: Colors.white,
                  )
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    ) ??
    false;

void _error(BuildContext context, String? message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message ?? 'Không thể hoàn tất thao tác.')),
  );
}
