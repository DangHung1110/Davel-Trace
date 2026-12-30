import 'dart:async';

import 'package:flutter/material.dart';

import '../../../shared/widgets/ai_assistant_chat.dart';
import '../../../shared/widgets/app_alerts.dart';
import '../../../shared/widgets/mvp3_components.dart';
import 'planning_steps.dart';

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

class ItineraryScreen extends StatefulWidget {
  const ItineraryScreen({
    super.key,
    required this.state,
    required this.onOpenMap,
    this.groupApi,
    this.onOpenManualMap,
    this.onFocusStopOnMap,
    this.onBack,
  });

  final AppState state;
  final ApiClient? groupApi;
  final VoidCallback? onBack;
  final VoidCallback onOpenMap;
  final VoidCallback? onOpenManualMap;
  final void Function(int stopIndex, {bool manualRoute})? onFocusStopOnMap;

  Future<void> openTripEditor(BuildContext context, {Trip? trip}) =>
      _openTripEditorForState(context, state, trip: trip);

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
          unresolved: proposal.unresolved,
          assumptions: proposal.assumptions,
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
      if (context.mounted) {
        if (state.errorMessage != null) {
          showAppError(context, state.errorMessage!);
        } else if (state.aiMessage != null) {
          showAppAlert(context, state.aiMessage!, kind: AppAlertKind.warning);
        } else if (state.planAlternatives.isNotEmpty) {
          showAppSuccess(context, state.plannerMessage);
        }
      }
    }
  }

  @override
  State<ItineraryScreen> createState() => _ItineraryScreenState();
}

Future<void> _openTripEditorForState(
  BuildContext context,
  AppState state, {
  Trip? trip,
}) async {
  final data = await Navigator.of(context).push<Map<String, dynamic>>(
    MaterialPageRoute(builder: (_) => TripEditor(trip: trip)),
  );
  if (data == null || !context.mounted) return;
  try {
    if (trip == null) {
      await state.createTrip(data);
      if (context.mounted) {
        showAppSuccess(context, 'Đã tạo chuyến đi mới.');
      }
    } else {
      await state.updateActiveTrip(data);
      if (context.mounted) {
        showAppSuccess(context, 'Đã cập nhật thông tin chuyến đi.');
      }
    }
  } on ApiException catch (error) {
    if (trip != null &&
        error.code == 'DATE_REDUCTION_CONFIRMATION_REQUIRED' &&
        context.mounted) {
      final confirmed = await _confirm(
        context,
        'Xóa các ngày bị rút ngắn?',
        'Các hoạt động trong những ngày bị loại khỏi chuyến đi sẽ bị xóa.',
      );
      if (!confirmed) {
        state.clearError();
        return;
      }
      try {
        await state.updateActiveTrip(data, confirmRemovedDays: true);
        if (context.mounted) {
          showAppSuccess(context, 'Đã cập nhật thời gian chuyến đi.');
        }
      } catch (_) {
        if (context.mounted) _error(context, state.errorMessage);
      }
      return;
    }
    if (context.mounted) _error(context, state.errorMessage);
  } catch (_) {
    if (context.mounted) _error(context, state.errorMessage);
  }
}

class _ItineraryScreenState extends State<ItineraryScreen> {
  int _scheduleTab = 0; // 0 = Lịch trình đề xuất, 1 = Điểm tự thêm

  AppState get state => widget.state;

  Future<void> _runAction(
    BuildContext context,
    Future<void> Function() action, {
    String? successMessage,
  }) async {
    try {
      await action();
      if (successMessage != null && context.mounted) {
        showAppSuccess(context, successMessage);
      }
    } catch (_) {
      if (context.mounted) _error(context, state.errorMessage);
    }
  }

  Future<void> _tripEditor(BuildContext context, {Trip? trip}) =>
      _openTripEditorForState(context, state, trip: trip);

  Future<void> _activityEditor(
    BuildContext context, {
    ActivityItem? activity,
  }) async {
    final data = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => ActivityEditor(state: state, activity: activity),
    );
    if (data == null || !context.mounted) return;
    try {
      await state.saveActivity(existing: activity, data: data);
      if (context.mounted) {
        showAppSuccess(
          context,
          activity == null
              ? 'Đã thêm hoạt động mới.'
              : 'Đã cập nhật hoạt động.',
        );
      }
    } catch (_) {
      if (context.mounted) _error(context, state.errorMessage);
    }
  }

  Future<void> _deleteTrip(BuildContext context) async {
    if (!await _confirm(
      context,
      'Xóa chuyến đi?',
      'Chuyến đi sẽ được chuyển vào Kho lưu trữ (có thể khôi phục trong 30 ngày hoặc xóa vĩnh viễn).',
    )) {
      return;
    }
    try {
      await state.deleteActiveTrip();
      if (context.mounted) {
        showAppSuccess(context, 'Đã chuyển chuyến đi vào Kho lưu trữ.');
        widget.onBack?.call();
      }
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
    final tripActions = trip == null
        ? const SizedBox.shrink()
        : Material(
            color: MediaQuery.sizeOf(context).width >= 1160
                ? const Color(0xff006954)
                : Colors.black45,
            borderRadius: BorderRadius.circular(32),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton.icon(
                  key: const Key('open-trip-map-button'),
                  onPressed: widget.onOpenMap,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    minimumSize: const Size(0, 36),
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Icons.map_rounded, size: 17),
                  label: const Text(
                    'Bản đồ',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  enabled: !state.isMutating && !state.isPlanning,
                  tooltip: 'Tùy chọn chuyến đi',
                  iconColor: Colors.white,
                  onSelected: (value) {
                    if (value == 'edit') {
                      _tripEditor(context, trip: trip);
                    }
                    if (value == 'delete') {
                      _deleteTrip(context);
                    }
                    if (value == 'clear') {
                      _runAction(context, state.clearActiveTrip);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Sửa chuyến đi')),
                    PopupMenuItem(
                      value: 'clear',
                      child: Text('Bỏ chọn chuyến đang dùng'),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Xóa chuyến đi'),
                    ),
                  ],
                ),
              ],
            ),
          );
    return ColoredBox(
      color: context.mvp3.paper,
      child: Column(
        children: [
          AppHeader(
            compact: true,
            section: 'Lịch trình',
            trailing: widget.onBack == null
                ? null
                : TextButton.icon(
                    key: const Key('back-to-trips'),
                    onPressed: widget.onBack,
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
                        if (MediaQuery.sizeOf(context).width >= 1160)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  trip.title,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                              ),
                              const SizedBox(width: 8),
                              tripActions,
                            ],
                          )
                        else
                          Mvp3TripCoverCard(
                            title: trip.title,
                            subtitle:
                                '${_shortDate(trip.startDate)}${trip.startDate == trip.endDate ? '' : ' đến ${_shortDate(trip.endDate)}'} · ${trip.travelers} người',
                            height: 186,
                            topAction: tripActions,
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
                              background: context.mvp3.soft,
                              foreground: context.mvp3.accent,
                            ),
                            StatusPill(
                              icon: Icons.payments_outlined,
                              label: moneyVnd(trip.budgetVnd),
                              background: context.mvp3.ground,
                              foreground: context.mvp3.ink,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (savedPlan != null ||
                            dayActivities.any((a) => a.poiId != null))
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  key: const Key('open-planning-button'),
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 48),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: state.isMutating
                                      ? null
                                      : () => Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) => PlanningScreen(
                                              state: state,
                                              groupApi: widget.groupApi,
                                              onOpenMap: widget.onOpenMap,
                                            ),
                                          ),
                                        ),
                                  icon: const Icon(
                                    Icons.route_rounded,
                                    size: 18,
                                  ),
                                  label: const Text(
                                    'Lập lịch',
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  key: const Key('itinerary-view-map-button'),
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 48),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: savedPlan != null
                                      ? widget.onOpenMap
                                      : (widget.onOpenManualMap ??
                                            widget.onOpenMap),
                                  icon: const Icon(Icons.map_rounded, size: 18),
                                  label: const Text(
                                    'Xem bản đồ 3D',
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              key: const Key('open-planning-button'),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: state.isMutating
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => PlanningScreen(
                                          state: state,
                                          groupApi: widget.groupApi,
                                          onOpenMap: widget.onOpenMap,
                                        ),
                                      ),
                                    ),
                              icon: const Icon(Icons.route_rounded, size: 19),
                              label: const Text('Lập lịch cho chuyến đi'),
                            ),
                          ),
                        if (itinerary != null) ...[
                          for (final warning
                              in itinerary.warnings
                                  .map(friendlyPlanWarning)
                                  .whereType<String>()
                                  .toSet()) ...[
                            const SizedBox(height: 10),
                            SurfaceCard(
                              color: context.mvp3.isDark
                                  ? const Color(0xFF282218)
                                  : const Color(0xFFFAF6EC),
                              borderColor: context.mvp3.line,
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    color: context.mvp3.isDark
                                        ? const Color(0xFFF3C669)
                                        : const Color(0xFF9A6700),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      warning,
                                      style: TextStyle(
                                        color: context.mvp3.ink,
                                        fontSize: 12.5,
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 18),
                        if (state.tripDates.length > 1) ...[
                          _DaySelector(state: state),
                          const SizedBox(height: 16),
                        ],
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: context.mvp3.ground,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: context.mvp3.line),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _ScheduleModeTab(
                                  key: const Key('itinerary-planned-tab'),
                                  label: savedPlan != null
                                      ? 'Lịch trình (${savedPlan.plan.activities.length})'
                                      : 'Lịch trình đề xuất',
                                  selected: _scheduleTab == 0,
                                  onTap: () => setState(() => _scheduleTab = 0),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: _ScheduleModeTab(
                                  key: const Key('itinerary-manual-tab'),
                                  label: dayActivities.isEmpty
                                      ? 'Điểm tự thêm'
                                      : 'Điểm tự thêm (${dayActivities.length})',
                                  selected: _scheduleTab == 1,
                                  onTap: () => setState(() => _scheduleTab = 1),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (_scheduleTab == 0) ...[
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
                                    onLocate: () {
                                      final focus = widget.onFocusStopOnMap;
                                      if (focus != null) {
                                        focus(index, manualRoute: false);
                                      } else {
                                        widget.onOpenMap();
                                      }
                                    },
                                  ),
                                PlanMetadata(
                                  key: const Key('saved-plan-metadata'),
                                  plan: savedPlan.plan,
                                  padding: const EdgeInsets.only(top: 10),
                                ),
                              ],
                            )
                          else
                            const _EmptyActivities(),
                        ] else ...[
                          SectionHeader(
                            title: 'Ghi chú & Điểm tự thêm',
                            trailing:
                                widget.onOpenManualMap != null &&
                                    dayActivities.any((a) => a.poiId != null)
                                ? TextButton.icon(
                                    onPressed: widget.onOpenManualMap,
                                    icon: const Icon(
                                      Icons.map_outlined,
                                      size: 16,
                                    ),
                                    label: const Text('Xem bản đồ'),
                                  )
                                : null,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Lưu riêng các địa điểm hoặc ghi chú ngoài lịch trình đề xuất để không bị lẫn với tuyến đã tối ưu.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 12),
                          if (dayActivities.isEmpty)
                            SurfaceCard(
                              color: context.mvp3.ground,
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                'Chưa có điểm tự thêm nào trong ngày này.',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            )
                          else
                            ...dayActivities.indexed.map((entry) {
                              final manualGeoIndex = dayActivities
                                  .take(entry.$1)
                                  .where((a) => a.poiId != null)
                                  .length;
                              return _ActivityTile(
                                activity: entry.$2,
                                index: entry.$1,
                                busy: state.isMutating,
                                onLocate: entry.$2.poiId == null
                                    ? null
                                    : () {
                                        final focus = widget.onFocusStopOnMap;
                                        if (focus != null) {
                                          focus(
                                            manualGeoIndex,
                                            manualRoute: true,
                                          );
                                        } else {
                                          (widget.onOpenManualMap ??
                                                  widget.onOpenMap)
                                              .call();
                                        }
                                      },
                                onEdit: () => _activityEditor(
                                  context,
                                  activity: entry.$2,
                                ),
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
                                    if (context.mounted) {
                                      showAppSuccess(
                                        context,
                                        'Đã xóa hoạt động "${entry.$2.title}".',
                                      );
                                    }
                                  } catch (_) {
                                    if (context.mounted) {
                                      _error(context, state.errorMessage);
                                    }
                                  }
                                },
                                onStatus: (status) => _runAction(
                                  context,
                                  () =>
                                      state.setActivityStatus(entry.$2, status),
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
                              );
                            }),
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
                            label: const Text('Thêm điểm tự chọn'),
                          ),
                        ],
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
    this.onOpenMap,
  });
  final AppState state;
  final ApiClient? groupApi;
  final bool startWithPrompt;
  final VoidCallback? onOpenMap;

  Future<void> _editTripDetails(BuildContext context, Trip trip) async {
    final data = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => TripEditor(trip: trip)),
    );
    if (data == null || !context.mounted) return;
    try {
      await state.updateActiveTrip(data);
      if (context.mounted) {
        showAppSuccess(context, 'Đã cập nhật thông tin chuyến đi.');
      }
    } on ApiException catch (error) {
      if (error.code == 'DATE_REDUCTION_CONFIRMATION_REQUIRED' &&
          context.mounted) {
        final confirmed = await _confirm(
          context,
          'Xóa các ngày bị rút ngắn?',
          'Các hoạt động trong những ngày bị loại khỏi chuyến đi sẽ bị xóa.',
        );
        if (!confirmed) {
          state.clearError();
          return;
        }
        try {
          await state.updateActiveTrip(data, confirmRemovedDays: true);
          if (context.mounted) {
            showAppSuccess(context, 'Đã cập nhật thời gian chuyến đi.');
          }
        } catch (_) {
          if (context.mounted) _error(context, state.errorMessage);
        }
        return;
      }
      if (context.mounted) _error(context, state.errorMessage);
    } catch (_) {
      if (context.mounted) _error(context, state.errorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          groupApi == null ? 'Lập lịch chuyến đi' : 'Lập lịch cho nhóm',
        ),
      ),
      body: AnimatedBuilder(
        animation: state,
        builder: (context, _) {
          final trip = state.activeTrip;
          if (trip == null && !state.isDemoManagement) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: SurfaceCard(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconBadge(
                        icon: Icons.luggage_outlined,
                        background: t.soft,
                        foreground: t.accent,
                        size: 52,
                        iconSize: 24,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Chuyến đi không còn khả dụng',
                        style: Theme.of(context).textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Chuyến đi này đã bị xóa hoặc bỏ chọn. Hãy quay lại chọn chuyến đi khác.',
                        style: Theme.of(context).textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text('Quay lại danh sách chuyến đi'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PlanningSteps(
                    step:
                        state.isPlanning ||
                            state.isInterpreting ||
                            state.aiProposal != null
                        ? 2
                        : state.planAlternatives.isNotEmpty
                        ? 3
                        : 1,
                  ),
                  if (state.isPlanning || state.isInterpreting) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        state.isInterpreting
                            ? 'Đang đọc mong muốn của bạn'
                            : 'Đang xếp lịch trình',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      color: t.accent,
                      backgroundColor: t.soft,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    const SizedBox(height: 18),
                  ] else if (!state.isDemoManagement &&
                      state.planAlternatives.isEmpty &&
                      state.aiProposal == null) ...[
                    Text(
                      'Bạn muốn đi đâu ở Đà Nẵng?',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(
                    trip?.title ?? 'Chuyến đi',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    groupApi == null
                        ? 'Lịch trình chỉ thay đổi khi bạn xác nhận một phương án.'
                        : 'Cả nhóm sẽ nhận được phương án để xem và bình chọn. Bạn chốt lịch khi đã sẵn sàng.',
                  ),
                  if (groupApi != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: state.isPlanning
                            ? null
                            : () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back),
                        label: const Text('Quay lại Lịch nhóm'),
                      ),
                    ),
                  if (trip != null && !state.isDemoManagement) ...[
                    const SizedBox(height: 10),
                    SurfaceCard(
                      key: const Key('planning-trip-summary-card'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          IconBadge(
                            icon: Icons.calendar_month_rounded,
                            background: t.soft,
                            foreground: t.accent,
                            size: 34,
                            iconSize: 18,
                            radius: 10,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${trip.startDate == trip.endDate ? _shortDate(trip.startDate) : '${_shortDate(trip.startDate)} – ${_shortDate(trip.endDate)}'} · ${trip.dayStart.substring(0, 5)}–${trip.dayEnd.substring(0, 5)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontSize: 13.5),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${moneyVnd(trip.budgetVnd)} · ${trip.travelers} người',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.numeric(
                                    Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: t.muted),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            key: const Key('planning-edit-trip-button'),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                            ),
                            onPressed: state.isPlanning || state.isMutating
                                ? null
                                : () => _editTripDetails(context, trip),
                            icon: const Icon(Icons.edit_outlined, size: 15),
                            label: const Text('Sửa'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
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
                    onOpenMap: onOpenMap,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PlanningPanel extends StatefulWidget {
  const _PlanningPanel({
    required this.state,
    this.groupApi,
    required this.startWithPrompt,
    this.onOpenMap,
  });
  final AppState state;
  final ApiClient? groupApi;
  final bool startWithPrompt;
  final VoidCallback? onOpenMap;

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
          _placeNames.remove(id);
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
      useRootNavigator: true,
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
    if (state.activeTrip?.id == null) return;
    await showAiAssistantChat(
      context,
      state: state,
      isGroup: widget.groupApi != null,
    );
  }

  Future<void> _showHistory(BuildContext context) async {
    await state.loadItineraryHistory();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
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
                                  if (context.mounted) {
                                    if (state.errorMessage != null) {
                                      showAppError(
                                        context,
                                        state.errorMessage!,
                                      );
                                    } else {
                                      showAppSuccess(
                                        context,
                                        'Đã chuyển sang lịch ${version.ordinal}.',
                                      );
                                    }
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
        if (!state.isDemoManagement) const SizedBox(height: 12),
        if (!state.isDemoManagement)
          FilledButton.icon(
            key: const Key('request-ai-interpretation'),
            onPressed: busy ? null : () => _interpret(context),
            icon: const Icon(Icons.forum_outlined, size: 18),
            label: Text(
              state.isInterpreting
                  ? 'Trợ lý AI đang phân tích…'
                  : 'Trò chuyện với trợ lý AI',
            ),
          ),
        if (!state.isDemoManagement) const SizedBox(height: 12),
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
            color: stale
                ? (context.mvp3.isDark
                      ? const Color(0xFF332917)
                      : const Color(0xFFFFF1E3))
                : context.mvp3.ground,
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  stale ? Icons.cloud_off_outlined : Icons.info_outline,
                  color: stale ? AppColors.warning : context.mvp3.accent,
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
            child: KeyedSubtree(
              key: const Key('planning-action-error'),
              child: AppInlineAlert(
                message: state.errorMessage!,
                onDismiss: state.clearError,
              ),
            ),
          ),
        if (!state.isDemoManagement)
          OutlinedButton(
            key: const Key('request-plan-button'),
            onPressed: busy
                ? null
                : () async {
                    await state.requestPlan(group: widget.groupApi != null);
                    if (!context.mounted) return;
                    if (state.errorMessage != null) {
                      showAppError(context, state.errorMessage!);
                    } else if (state.planAlternatives.isNotEmpty) {
                      showAppSuccess(context, state.plannerMessage);
                    }
                  },
            child: Text(
              state.isPlanning
                  ? 'Đang lập phương án…'
                  : widget.groupApi == null
                  ? 'Lập từ thông tin đã lưu'
                  : 'Tạo phương án để nhóm xem',
            ),
          ),
        if (state.aiMessage != null) ...[
          const SizedBox(height: 8),
          KeyedSubtree(
            key: const Key('planning-ai-message'),
            child: AppInlineAlert(
              message: state.aiMessage!,
              kind: AppAlertKind.info,
            ),
          ),
        ],
        if (state.aiProposal case final proposal?) ...[
          const SizedBox(height: 8),
          SurfaceCard(
            key: const Key('planning-ai-proposal'),
            color: context.mvp3.ground,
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
              onInspect: () => state.selectPreviewAlternative(plan),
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
                  if (!context.mounted) return;
                  if (state.errorMessage != null) {
                    showAppError(context, state.errorMessage!);
                  } else if (state.acceptance != null) {
                    showAppSuccess(context, 'Đã lưu lịch trình vào chuyến đi.');
                  }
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
                  if (!context.mounted) return;
                  if (state.errorMessage != null) {
                    showAppError(context, state.errorMessage!);
                  } else {
                    showAppSuccess(context, 'Đã tính lại lịch với "$name".');
                  }
                }
              },
              onPreview: state.activeTrip == null
                  ? null
                  : () => _previewPlan(plan),
              onViewSaved: () => Navigator.of(context).pop(),
              onViewSavedMap: widget.onOpenMap == null
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.onOpenMap!();
                    },
            ),
          ),
        ),
        if (!state.isDemoManagement && state.activeAlternative != null) ...[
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
                  side: const BorderSide(color: Color(0xFFBAE6FD)),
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
                            final ok = await state.requestReplan(
                              remainingFrom: input.remainingFrom,
                              currentLocation: input.currentLocation,
                            );
                            if (context.mounted) {
                              if (ok) {
                                showAppSuccess(context, state.plannerMessage);
                              } else if (state.errorMessage != null) {
                                showAppError(context, state.errorMessage!);
                              }
                            }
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
    this.onInspect,
    this.onKeepPlace,
    this.onPreview,
    this.onViewSaved,
    this.onViewSavedMap,
    this.previewOnly = false,
  });

  final PlanAlternative plan;
  final bool selected;
  final bool accepted;
  final bool isLive;
  final bool busy;
  final VoidCallback onSelect;
  final VoidCallback? onInspect;
  final void Function(String id, String name)? onKeepPlace;
  final Future<PoiItem?> Function(String) resolvePlace;
  final VoidCallback? onPreview;
  final VoidCallback? onViewSaved;
  final VoidCallback? onViewSavedMap;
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
    return SurfaceCard(
      key: Key('alternative-${plan.id}'),
      elevated: true,
      radius: 18,
      onTap: onInspect,
      borderColor: accepted || selected
          ? context.mvp3.accent
          : context.mvp3.line,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  profileTitle,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: context.mvp3.ink,
                  ),
                ),
              ),
              if (!plan.selectable)
                StatusPill(
                  label: 'Đã lỗi thời',
                  background: context.mvp3.isDark
                      ? const Color(0xFF282218)
                      : const Color(0xFFFAF6EC),
                  foreground: context.mvp3.isDark
                      ? const Color(0xFFF3C669)
                      : const Color(0xFF9A6700),
                )
              else if (accepted)
                StatusPill(
                  icon: Icons.check_circle_rounded,
                  label: 'Đã lưu',
                  background: context.mvp3.soft,
                  foreground: context.mvp3.accent,
                )
              else if (selected)
                StatusPill(
                  label: 'Đang chọn',
                  background: context.mvp3.soft,
                  foreground: context.mvp3.accent,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StatusPill(
                icon: Icons.place_outlined,
                label: '${plan.activities.length} điểm',
                background: context.mvp3.ground,
                foreground: context.mvp3.muted,
              ),
              StatusPill(
                icon: Icons.route_outlined,
                label:
                    '${plan.totalKm.toStringAsFixed(1).replaceAll('.', ',')} km',
                background: context.mvp3.ground,
                foreground: context.mvp3.muted,
              ),
              StatusPill(
                icon: Icons.payments_outlined,
                label: 'Dự kiến ${moneyVnd(plan.totalCost)}',
                background: context.mvp3.ground,
                foreground: context.mvp3.ink,
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (var dayIdx = 0; dayIdx < plan.daysInPlan.length; dayIdx++) ...[
            Builder(
              builder: (context) {
                final t = context.mvp3;
                final day = plan.daysInPlan[dayIdx];
                final dayActs = plan.activitiesForDay(day);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (plan.daysInPlan.length > 1 || day > 1) ...[
                      if (dayIdx > 0) ...[
                        const SizedBox(height: 6),
                        Divider(height: 20, color: t.line),
                      ],
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            Text(
                              'Ngày $day',
                              style: text.titleSmall?.copyWith(
                                color: t.ink,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: t.soft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${dayActs.length} điểm',
                                style: TextStyle(
                                  color: t.accent,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    for (var i = 0; i < dayActs.length; i++)
                      Builder(
                        builder: (context) {
                          final activity = dayActs[i];
                          final isLast = i == dayActs.length - 1;
                          final start =
                              '${activity['start'] ?? activity['start_time'] ?? ''}';
                          final end =
                              '${activity['end'] ?? activity['end_time'] ?? ''}';
                          return IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  width: 46,
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 1),
                                    child: Text(
                                      start,
                                      style: AppTheme.numeric(
                                        text.labelMedium?.copyWith(
                                          color: t.accent,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 18,
                                  child: Column(
                                    children: [
                                      const SizedBox(height: 5),
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: i == 0 ? t.accent : t.paper,
                                          border: Border.all(
                                            color: t.accent,
                                            width: 1.8,
                                          ),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      if (!isLast)
                                        Expanded(
                                          child: Container(
                                            width: 1.5,
                                            margin: const EdgeInsets.symmetric(
                                              vertical: 3,
                                            ),
                                            color: t.line,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      bottom: isLast ? 4 : 11,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        FutureBuilder<PoiItem?>(
                                          future:
                                              activity['name'] != null ||
                                                  activity['title'] != null
                                              ? null
                                              : resolvePlace(
                                                  activity['poi_id']
                                                          ?.toString() ??
                                                      '',
                                                ),
                                          builder: (_, snapshot) => Text(
                                            '${activity['name'] ?? activity['title'] ?? snapshot.data?.name ?? (snapshot.connectionState == ConnectionState.waiting ? 'Đang tải địa điểm…' : 'Chưa tải được tên địa điểm')}',
                                            style: text.bodyMedium?.copyWith(
                                              color: t.ink,
                                              fontWeight: FontWeight.w500,
                                              height: 1.32,
                                            ),
                                          ),
                                        ),
                                        if (end.isNotEmpty && end != start)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 2,
                                            ),
                                            child: Text(
                                              '$start – $end',
                                              style: AppTheme.numeric(
                                                text.bodySmall?.copyWith(
                                                  color: t.muted,
                                                  fontSize: 11.5,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                  ],
                );
              },
            ),
          ],
          PlanMetadata(plan: plan, padding: const EdgeInsets.only(top: 10)),
          for (final conflict in plan.mustVisitConflicts)
            if (conflict['poi_id'] case final String id)
              if (!plan.mustVisitOverride.contains(id))
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: context.mvp3.isDark
                        ? const Color(0xFF282218)
                        : const Color(0xFFFAF6EC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: context.mvp3.line),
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
                        style: text.bodySmall?.copyWith(
                          color: context.mvp3.ink,
                        ),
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
          const SizedBox(height: 12),
          if (accepted) ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('view-accepted-itinerary'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: onViewSaved,
                    icon: const Icon(
                      Icons.check_circle_outline_rounded,
                      size: 18,
                    ),
                    label: const Text(
                      'Xem lịch trình',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (onViewSavedMap != null || onPreview != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('view-accepted-on-map'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: onViewSavedMap ?? onPreview,
                      icon: const Icon(Icons.map_rounded, size: 18),
                      label: const Text(
                        'Xem bản đồ 3D',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ] else ...[
            if (onPreview != null && plan.activities.isNotEmpty)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: Key('preview-plan-${plan.id}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    side: BorderSide(color: context.mvp3.line),
                    foregroundColor: context.mvp3.ink,
                  ),
                  onPressed: onPreview,
                  icon: Icon(
                    Icons.route_outlined,
                    size: 18,
                    color: context.mvp3.accent,
                  ),
                  label: const Text('Xem lộ trình dự kiến'),
                ),
              ),
            if (isLive &&
                !previewOnly &&
                plan.gatePassed &&
                plan.selectable) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: Key('accept-plan-${plan.id}'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: busy ? null : onSelect,
                  child: const Text('Chọn lịch này'),
                ),
              ),
            ],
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
  const TripArchiveButton({
    super.key,
    required this.state,
    this.groupTripIds = const {},
    this.onRestored,
  });

  final AppState state;
  final Set<String> groupTripIds;
  final VoidCallback? onRestored;

  Future<void> _handleRestore(
    NavigatorState hostNav,
    Trip trip, {
    NavigatorState? sheetNav,
  }) async {
    final wasGroup = groupTripIds.contains(trip.id);
    if (wasGroup) {
      if (!hostNav.mounted) return;
      final proceed = await _confirm(
        hostNav.context,
        'Khôi phục thành lịch cá nhân?',
        'Chuyến đi nhóm này đã chuyển vào Kho lưu trữ. Khi khôi phục sẽ tách thành lịch trình cá nhân riêng và cần chọn lại ngày, giờ phù hợp.',
        destructive: false,
      );
      if (!proceed || !hostNav.mounted) return;
    }
    // Dismiss the archive bottom sheet immediately for snappy UX and to prevent double-taps.
    if (sheetNav != null && sheetNav.canPop()) {
      sheetNav.pop();
    }
    try {
      final restored = await state.restoreTrip(trip);
      if (!hostNav.mounted) return;
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final needsNewDates = restored.endDate.isBefore(today);
      final suggestedStart = needsNewDates
          ? today.add(const Duration(days: 1))
          : restored.startDate;
      // Select restored trip before opening editor so saving edits updates the restored trip.
      await state.selectTrip(restored);
      if (!hostNav.mounted) return;
      final edited = await hostNav.push<Map<String, dynamic>>(
        MaterialPageRoute(
          builder: (_) => TripEditor(
            trip: restored,
            initialStartOverride: suggestedStart,
            bannerMessage: wasGroup
                ? 'Đã tách thành lịch cá nhân riêng. Hãy cập nhật lại ngày và khung giờ phù hợp.'
                : 'Hãy kiểm tra và cập nhật lại ngày, khung giờ cho chuyến đi vừa khôi phục.',
          ),
        ),
      );
      if (edited != null && hostNav.mounted) {
        try {
          await state.updateActiveTrip(edited, confirmRemovedDays: true);
        } catch (_) {
          if (hostNav.mounted) _error(hostNav.context, state.errorMessage);
        }
      }
      if (hostNav.mounted) {
        showAppSuccess(
          hostNav.context,
          wasGroup
              ? 'Đã khôi phục "${trip.title}" thành lịch cá nhân riêng.'
              : 'Đã khôi phục chuyến đi "${trip.title}".',
        );
      }
      onRestored?.call();
    } catch (_) {
      if (hostNav.mounted) _error(hostNav.context, state.errorMessage);
    }
  }

  Future<void> _handlePurge(
    NavigatorState hostNav,
    Trip trip, {
    NavigatorState? detailNav,
  }) async {
    if (!hostNav.mounted) return;
    final confirmed = await _confirm(
      hostNav.context,
      'Xóa vĩnh viễn chuyến đi?',
      'Chuyến đi "${trip.title}" sẽ bị xóa hẳn khỏi Kho lưu trữ và không thể khôi phục lại.',
    );
    if (!confirmed || !hostNav.mounted) return;
    try {
      await state.purgeTrip(trip);
      if (detailNav != null && detailNav.canPop()) {
        detailNav.pop();
      }
      if (hostNav.mounted) {
        showAppSuccess(
          hostNav.context,
          'Đã xóa vĩnh viễn chuyến đi "${trip.title}".',
        );
      }
    } catch (_) {
      if (hostNav.mounted) _error(hostNav.context, state.errorMessage);
    }
  }

  Future<void> _openArchivedDetail(
    NavigatorState hostNav,
    Trip trip, {
    required bool isDeleted,
    NavigatorState? sheetNav,
  }) async {
    // Close the modal bottom sheet FIRST so users cannot spam multiple stacked pages.
    if (sheetNav != null && sheetNav.canPop()) {
      sheetNav.pop();
    }
    if (!hostNav.mounted) return;
    await hostNav.push<void>(
      MaterialPageRoute(
        builder: (detailContext) => _ArchivedTripDetailPage(
          state: state,
          trip: trip,
          isDeleted: isDeleted,
          wasGroup: groupTripIds.contains(trip.id),
          onRestore: () async {
            final detailNav = Navigator.of(detailContext);
            if (detailNav.canPop()) detailNav.pop();
            await _handleRestore(hostNav, trip);
          },
          onPurge: () => _handlePurge(
            hostNav,
            trip,
            detailNav: Navigator.of(detailContext),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = state.archivedTrips.length + state.deletedTrips.length;
    return OutlinedButton.icon(
      key: const Key('open-trip-archive-button'),
      icon: const Icon(Icons.inventory_2_outlined),
      label: Text('Kho lưu trữ ($total)'),
      onPressed: () {
        // Capture stable ancestor Navigator BEFORE opening sheet so restoring the
        // last archived item (which unmounts TripArchiveButton) never aborts!
        final hostNav = Navigator.of(context);
        var sheetActionBusy = false;
        showModalBottomSheet<void>(
          context: context,
          useRootNavigator: true,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (sheetContext) => AnimatedBuilder(
            animation: state,
            builder: (sheetContext, _) {
              final t = sheetContext.mvp3;
              final combined = <({Trip trip, bool isDeleted})>[
                for (final trip in state.archivedTrips)
                  (trip: trip, isDeleted: false),
                for (final trip in state.deletedTrips)
                  (trip: trip, isDeleted: true),
              ];
              final now = DateTime.now();
              final today = DateTime(now.year, now.month, now.day);
              return SafeArea(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.78,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Kho lưu trữ chuyến đi',
                              style: Theme.of(sheetContext)
                                  .textTheme
                                  .titleLarge,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Bấm vào chuyến đi để xem lại thông tin, khôi phục thành lịch cá nhân hoặc xóa vĩnh viễn.',
                              style: Theme.of(sheetContext).textTheme.bodySmall
                                  ?.copyWith(color: t.muted),
                            ),
                          ],
                        ),
                      ),
                      if (combined.isEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                          child: Text(
                            'Kho lưu trữ hiện đang trống.',
                            style: Theme.of(sheetContext).textTheme.bodyMedium,
                          ),
                        )
                      else
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: combined.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, index) {
                              final entry = combined[index];
                              final trip = entry.trip;
                              final expired = trip.endDate.isBefore(today);
                              final wasGroup = groupTripIds.contains(trip.id);
                              final statusLabel = entry.isDeleted
                                  ? 'Đã xóa'
                                  : expired
                                  ? 'Đã quá ngày'
                                  : 'Đã lưu trữ';
                              void triggerView() {
                                if (sheetActionBusy || state.isMutating) return;
                                sheetActionBusy = true;
                                unawaited(
                                  _openArchivedDetail(
                                    hostNav,
                                    trip,
                                    isDeleted: entry.isDeleted,
                                    sheetNav: Navigator.of(sheetContext),
                                  ),
                                );
                              }

                              void triggerRestore() {
                                if (sheetActionBusy || state.isMutating) return;
                                sheetActionBusy = true;
                                unawaited(
                                  _handleRestore(
                                    hostNav,
                                    trip,
                                    sheetNav: Navigator.of(sheetContext),
                                  ).whenComplete(() => sheetActionBusy = false),
                                );
                              }

                              void triggerPurge() {
                                if (sheetActionBusy || state.isMutating) return;
                                sheetActionBusy = true;
                                unawaited(
                                  _handlePurge(
                                    Navigator.of(sheetContext),
                                    trip,
                                  ).whenComplete(() => sheetActionBusy = false),
                                );
                              }

                              return SurfaceCard(
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  12,
                                  14,
                                  12,
                                ),
                                onTap: state.isMutating ? null : triggerView,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            trip.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(sheetContext)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        StatusPill(
                                          label: statusLabel,
                                          background: entry.isDeleted
                                              ? AppColors.errorSoft
                                              : t.soft,
                                          foreground: entry.isDeleted
                                              ? AppColors.error
                                              : t.accent,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${_shortDate(trip.startDate)} – ${_shortDate(trip.endDate)} · ${trip.travelers} người · ${moneyVnd(trip.budgetVnd)}',
                                      style: Theme.of(sheetContext)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: t.muted),
                                    ),
                                    if (wasGroup) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        'Chuyến đi nhóm cũ · Khôi phục thành lịch cá nhân riêng',
                                        style: TextStyle(
                                          color: t.accent,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            key: Key(
                                              'view-archived-${trip.id}',
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              minimumSize: const Size(0, 40),
                                              maximumSize: const Size(
                                                double.infinity,
                                                40,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                  ),
                                              textStyle: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            onPressed: state.isMutating
                                                ? null
                                                : triggerView,
                                            icon: const Icon(
                                              Icons.visibility_outlined,
                                              size: 15,
                                            ),
                                            label: const Text(
                                              'Xem',
                                              maxLines: 1,
                                              softWrap: false,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: FilledButton.tonalIcon(
                                            key: Key('restore-trip-${trip.id}'),
                                            style: FilledButton.styleFrom(
                                              minimumSize: const Size(0, 40),
                                              maximumSize: const Size(
                                                double.infinity,
                                                40,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                  ),
                                              textStyle: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            onPressed: state.isMutating
                                                ? null
                                                : triggerRestore,
                                            icon: const Icon(
                                              Icons.restore_rounded,
                                              size: 15,
                                            ),
                                            label: const Text(
                                              'Khôi phục',
                                              maxLines: 1,
                                              softWrap: false,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            key: Key('purge-trip-${trip.id}'),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: AppColors.error,
                                              side: const BorderSide(
                                                color: AppColors.error,
                                              ),
                                              minimumSize: const Size(0, 40),
                                              maximumSize: const Size(
                                                double.infinity,
                                                40,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                  ),
                                              textStyle: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            onPressed: state.isMutating
                                                ? null
                                                : triggerPurge,
                                            icon: const Icon(
                                              Icons.delete_forever_rounded,
                                              size: 15,
                                            ),
                                            label: const Text(
                                              'Xóa',
                                              maxLines: 1,
                                              softWrap: false,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _ArchivedTripDetailPage extends StatefulWidget {
  const _ArchivedTripDetailPage({
    required this.state,
    required this.trip,
    required this.isDeleted,
    required this.wasGroup,
    required this.onRestore,
    required this.onPurge,
  });

  final AppState state;
  final Trip trip;
  final bool isDeleted;
  final bool wasGroup;
  final VoidCallback onRestore;
  final VoidCallback onPurge;

  @override
  State<_ArchivedTripDetailPage> createState() =>
      _ArchivedTripDetailPageState();
}

class _ArchivedTripDetailPageState extends State<_ArchivedTripDetailPage> {
  late final Future<
    ({
      Trip trip,
      ItineraryData itinerary,
      ExpenseSummaryData summary,
      List<ExpenseItem> expenses,
      SavedItineraryPlan? savedPlan,
    })
  >
  _preview = widget.state.loadArchivedTripPreview(
    widget.trip,
    isDeleted: widget.isDeleted,
  );

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.trip.title)),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('archived-detail-purge'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error),
                  minimumSize: const Size(0, 48),
                  maximumSize: const Size(double.infinity, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: const StadiumBorder(),
                ),
                onPressed: widget.onPurge,
                icon: const Icon(Icons.delete_forever_rounded, size: 18),
                label: const Text(
                  'Xóa vĩnh viễn',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                key: const Key('archived-detail-restore'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  maximumSize: const Size(double.infinity, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: const StadiumBorder(),
                ),
                onPressed: widget.onRestore,
                icon: const Icon(Icons.restore_rounded, size: 18),
                label: const Text(
                  'Khôi phục',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
      body: FutureBuilder(
        future: _preview,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: AppInlineAlert(
                message: 'Không tải được đầy đủ chi tiết chuyến đi này. Bạn vẫn có thể khôi phục hoặc xóa vĩnh viễn.',
              ),
            );
          }
          final data = snapshot.data!;
          final trip = data.trip;
          final plannedStops = data.savedPlan?.plan.activities ?? const [];
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            children: [
              AppInlineAlert(
                kind: AppAlertKind.info,
                message: widget.wasGroup
                    ? 'Chuyến đi nhóm đã lưu trữ (chỉ xem). Nếu khôi phục, hệ thống sẽ tạo lịch cá nhân riêng và yêu cầu chọn lại giờ phù hợp.'
                    : 'Chuyến đi trong Kho lưu trữ (chỉ xem). Khôi phục nếu bạn muốn tiếp tục sử dụng lịch trình này.',
              ),
              const SizedBox(height: 12),
              SurfaceCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Thông tin chung', style: text.titleMedium),
                    const SizedBox(height: 10),
                    _PoiEvidenceRow(
                      label: 'Thời gian',
                      value:
                          '${_shortDate(trip.startDate)} – ${_shortDate(trip.endDate)}',
                    ),
                    _PoiEvidenceRow(
                      label: 'Khung giờ',
                      value:
                          '${trip.dayStart.substring(0, 5)} – ${trip.dayEnd.substring(0, 5)}',
                    ),
                    _PoiEvidenceRow(
                      label: 'Số người',
                      value: '${trip.travelers} người',
                    ),
                    _PoiEvidenceRow(
                      label: 'Ngân sách',
                      value: moneyVnd(trip.budgetVnd),
                    ),
                    _PoiEvidenceRow(
                      label: 'Đã chi',
                      value: moneyVnd(data.summary.spentVnd),
                    ),
                  ],
                ),
              ),
              if (plannedStops.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Lịch trình đã chốt (${plannedStops.length} điểm)',
                  style: text.titleMedium,
                ),
                const SizedBox(height: 8),
                SurfaceCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      for (final (i, stop) in plannedStops.indexed) ...[
                        if (i > 0) Divider(height: 16, color: t.line),
                        Row(
                          children: [
                            Text(
                              '${stop['start'] ?? stop['start_time'] ?? ''}',
                              style: AppTheme.numeric(
                                text.labelMedium?.copyWith(color: t.accent),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '${stop['name'] ?? stop['title'] ?? 'Điểm dừng'}',
                                style: text.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (data.itinerary.activities.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Điểm tự thêm (${data.itinerary.activities.length})',
                  style: text.titleMedium,
                ),
                const SizedBox(height: 8),
                SurfaceCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      for (final (i, item)
                          in data.itinerary.activities.indexed) ...[
                        if (i > 0) Divider(height: 16, color: t.line),
                        Row(
                          children: [
                            Text(
                              _clock(item.startAt),
                              style: AppTheme.numeric(
                                text.labelMedium?.copyWith(color: t.accent),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.title,
                                style: text.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (data.expenses.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Khoản chi đã ghi (${data.expenses.length})',
                  style: text.titleMedium,
                ),
                const SizedBox(height: 8),
                SurfaceCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      for (final (i, exp) in data.expenses.indexed) ...[
                        if (i > 0) Divider(height: 16, color: t.line),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                exp.label.isEmpty ? exp.category : exp.label,
                                style: text.bodyMedium,
                              ),
                            ),
                            Text(
                              moneyVnd(exp.amountVnd),
                              style: AppTheme.numeric(
                                text.titleSmall?.copyWith(color: t.accent),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _DaySelector extends StatelessWidget {
  const _DaySelector({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final dates = state.tripDates;
    final useEqual =
        dates.length <= 3 && MediaQuery.textScalerOf(context).scale(14) <= 17;

    Widget buildDayTab(int index, {required bool expand}) {
      final date = dates[index];
      final selected =
          state.selectedTripDate != null &&
          DateUtils.isSameDay(state.selectedTripDate, date);
      final dayShort = '${date.day}/${date.month}';
      final tab = Material(
        color: selected ? t.paper : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        elevation: selected && !t.isDark ? 1 : 0,
        shadowColor: Colors.black12,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => state.selectTripDate(date),
          child: Container(
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            alignment: Alignment.center,
            decoration: selected && t.isDark
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: t.line),
                  )
                : null,
            child: Text(
              'Ngày ${index + 1} · $dayShort',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.numeric(
                TextStyle(
                  fontFamily: 'Be Vietnam Pro',
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? t.ink : t.muted,
                ),
              ),
            ),
          ),
        ),
      );
      return expand ? Expanded(child: tab) : tab;
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: t.ground,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: t.line),
      ),
      child: useEqual
          ? Row(
              children: [
                for (var index = 0; index < dates.length; index++) ...[
                  if (index > 0) const SizedBox(width: 4),
                  buildDayTab(index, expand: true),
                ],
              ],
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var index = 0; index < dates.length; index++) ...[
                    if (index > 0) const SizedBox(width: 4),
                    buildDayTab(index, expand: false),
                  ],
                ],
              ),
            ),
    );
  }
}

class _ScheduleModeTab extends StatelessWidget {
  const _ScheduleModeTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Material(
      color: selected ? t.paper : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      elevation: selected && !t.isDark ? 1 : 0,
      shadowColor: Colors.black12,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          alignment: Alignment.center,
          decoration: selected && t.isDark
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: t.line),
                )
              : null,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? t.accent : t.muted,
            ),
          ),
        ),
      ),
    );
  }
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
    this.onLocate,
  });

  final int index;
  final bool isLast;
  final String name;
  final String startTime;
  final String endTime;
  final int? dwellMinutes;
  final String category;
  final VoidCallback? onLocate;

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
    final (bg, fg, icon) = _categoryVisual();
    return Mvp3StopRow(
      index: index + 1,
      active: index == 0,
      showConnector: !isLast,
      timeText: startTime,
      title: name,
      subtitle: [
        if (endTime.isNotEmpty) 'Đến $endTime',
        if (dwellMinutes != null) 'Dừng $dwellMinutes phút',
      ].join(' · '),
      onTap: onLocate,
      trailing: Tooltip(
        message: 'Xem vị trí trên bản đồ',
        child: Material(
          color: bg,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: Key('locate-planned-stop-$index'),
            onTap: onLocate,
            child: SizedBox(
              width: 36,
              height: 36,
              child: Icon(icon, color: fg, size: 18),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyActivities extends StatelessWidget {
  const _EmptyActivities();

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return SurfaceCard(
      color: t.ground,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          IconBadge(
            icon: Icons.edit_calendar_rounded,
            background: t.paper,
            foreground: t.accent,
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
    this.onLocate,
  });

  final ActivityItem activity;
  final int index;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final ValueChanged<String> onStatus;
  final VoidCallback? onLocate;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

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
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Mvp3StopRow(
            timeText: _clock(activity.startAt),
            index: index + 1,
            active: activity.progressState == 'completed',
            showConnector: onMoveDown != null,
            title: activity.title,
            subtitle: 'Đến ${_clock(activity.endAt)}',
            onTap: busy ? null : onEdit,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onLocate != null)
                  Tooltip(
                    message: 'Xem vị trí trên bản đồ',
                    child: Material(
                      color: context.mvp3.soft,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: Key('locate-manual-stop-$index'),
                        onTap: busy ? null : onLocate,
                        child: Padding(
                          padding: const EdgeInsets.all(7),
                          child: Icon(
                            Icons.location_on_rounded,
                            size: 16,
                            color: context.mvp3.accent,
                          ),
                        ),
                      ),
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
          ),
          if (activity.notes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: context.mvp3.ground,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                activity.notes,
                style: text.bodySmall?.copyWith(color: context.mvp3.ink),
              ),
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
    );
  }
}

class TripEditor extends StatefulWidget {
  const TripEditor({
    super.key,
    this.trip,
    this.initialStartOverride,
    this.bannerMessage,
  });
  final Trip? trip;
  final DateTime? initialStartOverride;
  final String? bannerMessage;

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
        widget.initialStartOverride ??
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
              if (widget.bannerMessage != null) ...[
                AppInlineAlert(
                  kind: AppAlertKind.info,
                  message: widget.bannerMessage!,
                ),
                const SizedBox(height: 14),
              ],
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
                  child: Text(
                    _shortDate(_start),
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                style: Theme.of(context).textTheme.bodyLarge,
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
              if (_days > 2) ...[
                const SizedBox(height: 10),
                const AppInlineAlert(
                  kind: AppAlertKind.info,
                  message: 'Lập lịch AI tự động hiện tối ưu cho chuyến 1–2 ngày. Với chuyến dài hơn, bạn vẫn có thể thêm và sắp xếp hoạt động cho từng ngày.',
                ),
              ],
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
                style: Theme.of(context).textTheme.bodyLarge,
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
                style: Theme.of(context).textTheme.bodyLarge,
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
  Timer? _searchDebounce;
  int _searchEpoch = 0;
  String? _poiId;
  String? _selectedPoiName;
  String _category = 'visit';
  List<PoiItem> _results = [];
  bool _searching = false;
  bool _searchedEmpty = false;
  String? _searchError;

  static const _baseCategories = <String, String>{
    'visit': 'Tham quan',
    'food': 'Ăn uống',
    'transport': 'Di chuyển',
    'ticket': 'Vé',
    'nature': 'Thiên nhiên',
    'museum': 'Bảo tàng',
    'beach': 'Biển',
    'custom': 'Hoạt động riêng',
  };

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
          '${item == null ? 60 : item.endAt.difference(item.startAt).inMinutes.clamp(5, 960)}',
    );
    _cost = TextEditingController(text: '${item?.estimatedCostVnd ?? 0}');
    _poiId = item?.poiId;
    _selectedPoiName = item?.poiId != null ? item?.title : null;
    final rawCategory = item?.category.trim() ?? '';
    _category = rawCategory.isEmpty ? 'visit' : rawCategory;
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    for (final controller in [
      _title,
      _notes,
      _lat,
      _lon,
      _time,
      _duration,
      _cost,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onTitleChanged(String value) {
    final trimmed = value.trim();
    if (_poiId != null && trimmed != (_selectedPoiName ?? '').trim()) {
      setState(() {
        _poiId = null;
        _selectedPoiName = null;
      });
    }
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 260), () {
      if (mounted) unawaited(_findPoi(trimmed));
    });
  }

  Future<void> _findPoi([String? rawQuery]) async {
    final query = (rawQuery ?? _title.text).trim();
    final epoch = ++_searchEpoch;
    setState(() {
      _searching = true;
      _searchedEmpty = false;
      _searchError = null;
    });
    try {
      final found = await widget.state.searchPois(query);
      if (!mounted || epoch != _searchEpoch) return;
      setState(() {
        _results = found;
        _searchedEmpty = query.isNotEmpty && found.isEmpty;
      });
    } catch (_) {
      if (!mounted || epoch != _searchEpoch) return;
      setState(() {
        _results = [];
        _searchError =
            widget.state.errorMessage ?? 'Không thể tìm địa điểm lúc này.';
      });
    } finally {
      if (mounted && epoch == _searchEpoch) {
        setState(() => _searching = false);
      }
    }
  }

  void _selectPoi(PoiItem poi) {
    _searchDebounce?.cancel();
    _searchEpoch++;
    setState(() {
      _poiId = poi.id;
      _selectedPoiName = poi.name;
      _title.text = poi.name;
      _title.selection = TextSelection.collapsed(offset: poi.name.length);
      _lat.text = '${poi.latitude}';
      _lon.text = '${poi.longitude}';
      _results = [];
      _searching = false;
      _searchedEmpty = false;
      _searchError = null;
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
      useRootNavigator: true,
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
    FocusScope.of(context).unfocus();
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
      if (widget.state.isDemoManagement) ...{
        'latitude': double.tryParse(_lat.text) ?? 16.0544,
        'longitude': double.tryParse(_lon.text) ?? 108.2022,
      },
      'start_at': start.toIso8601String(),
      'end_at': end.toIso8601String(),
      'category': _category,
      'estimated_cost_vnd': int.parse(_cost.text),
    });
  }

  int? _toMinutes(String value) {
    final m = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)').firstMatch(value.trim());
    if (m == null) return null;
    return int.parse(m[1]!) * 60 + int.parse(m[2]!);
  }

  String? _validateStartTime(String? value) {
    final basic = _timeValidator(value);
    if (basic != null) return basic;
    final trip = widget.state.activeTrip;
    if (trip == null) return null;
    final startMin = _toMinutes(value!);
    final dayStartMin = _toMinutes(trip.dayStart);
    final dayEndMin = _toMinutes(trip.dayEnd);
    if (startMin != null && dayStartMin != null && startMin < dayStartMin) {
      return 'Từ ${trip.dayStart.substring(0, 5)} trở đi';
    }
    if (startMin != null && dayEndMin != null && startMin >= dayEndMin) {
      return 'Trước ${trip.dayEnd.substring(0, 5)}';
    }
    return null;
  }

  String? _validateDuration(String? value) {
    final number = int.tryParse(value?.trim() ?? '');
    if (number == null || number < 5) return 'Tối thiểu 5 phút';
    if (number > 960) return 'Tối đa 960 phút';
    final startMin = _toMinutes(_time.text);
    if (startMin != null && startMin + number > 23 * 60 + 59) {
      return 'Không vượt quá 23:59';
    }
    final trip = widget.state.activeTrip;
    final dayEndMin = trip == null ? null : _toMinutes(trip.dayEnd);
    if (startMin != null &&
        dayEndMin != null &&
        startMin + number > dayEndMin) {
      return 'Kết thúc trước ${trip!.dayEnd.substring(0, 5)}';
    }
    return null;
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
              'Nhập tên địa điểm để chọn từ gợi ý Đà Nẵng (hiển thị trên bản đồ) hoặc tự ghi hoạt động riêng.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('activity-title-field'),
              controller: _title,
              onChanged: _onTitleChanged,
              onTap: () {
                if (_results.isEmpty && _poiId == null && !_searching) {
                  unawaited(_findPoi(_title.text));
                }
              },
              textInputAction: TextInputAction.search,
              onFieldSubmitted: (value) => unawaited(_findPoi(value)),
              decoration: InputDecoration(
                labelText: 'Tên địa điểm',
                hintText: 'Gõ Cầu Rồng, biển Mỹ Khê, cà phê…',
                prefixIcon: const Icon(Icons.place_outlined, size: 20),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : _title.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Xóa',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchDebounce?.cancel();
                          _title.clear();
                          setState(() {
                            _poiId = null;
                            _selectedPoiName = null;
                            _results = [];
                            _searchedEmpty = false;
                            _searchError = null;
                          });
                        },
                      )
                    : null,
              ),
              validator: _required,
            ),
            if (_poiId != null) ...[
              const SizedBox(height: 8),
              Wrap(
                children: [
                  InputChip(
                    avatar: Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: context.mvp3.accent,
                    ),
                    label: const Text('Đã gắn điểm trên bản đồ'),
                    backgroundColor: context.mvp3.soft,
                    side: BorderSide(
                      color: context.mvp3.accent.withValues(alpha: 0.25),
                    ),
                    deleteIcon: const Icon(Icons.close_rounded, size: 16),
                    onDeleted: () => setState(() {
                      _poiId = null;
                      _selectedPoiName = null;
                    }),
                  ),
                ],
              ),
            ],
            if (_searchError != null) ...[
              const SizedBox(height: 8),
              AppInlineAlert(
                message: _searchError!,
                onDismiss: () => setState(() => _searchError = null),
              ),
            ] else if (_searchedEmpty && _poiId == null) ...[
              const SizedBox(height: 8),
              const AppInlineAlert(
                kind: AppAlertKind.info,
                message: 'Không có địa điểm trùng khớp trong danh mục — bạn vẫn có thể lưu làm hoạt động riêng.',
              ),
            ],
            if (_results.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Material(
                  color: context.mvp3.paper,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: context.mvp3.line),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _results.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: context.mvp3.line),
                      itemBuilder: (_, index) {
                        final poi = _results[index];
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            Icons.location_on_outlined,
                            size: 20,
                            color: context.mvp3.accent,
                          ),
                          title: Text(
                            poi.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            poiTypeLabel(poi.type),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: IconButton(
                            tooltip: 'Giờ mở cửa và giá',
                            icon: Icon(
                              Icons.info_outline_rounded,
                              size: 19,
                              color: context.mvp3.muted,
                            ),
                            onPressed: () => _showPoiDetails(poi),
                          ),
                          onTap: () => _selectPoi(poi),
                        );
                      },
                    ),
                  ),
                ),
              ),
            if (widget.state.isDemoManagement) ...[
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
            ],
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
                    validator: _validateStartTime,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _duration,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Số phút'),
                    validator: _validateDuration,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    style: Theme.of(context).textTheme.bodyLarge,
                    isExpanded: true,
                    initialValue: _category,
                    decoration: const InputDecoration(labelText: 'Loại'),
                    items: [
                      for (final entry in _baseCategories.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value),
                        ),
                      if (!_baseCategories.containsKey(_category))
                        DropdownMenuItem(
                          value: _category,
                          child: Text(poiTypeLabel(_category)),
                        ),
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
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: AppColors.error,
                    foregroundColor: Colors.white,
                  )
                : null,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    ) ??
    false;

void _error(BuildContext context, String? message) {
  showAppError(context, message ?? 'Không thể hoàn tất thao tác.');
}
