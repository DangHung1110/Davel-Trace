import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/observability/correlation_id.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';
import '../../map/map.dart';
import '../../planning/planning.dart';
import '../data/group_repository.dart';
import 'group_shared.dart';

const _profiles = {
  'fast': 'Đi được nhiều điểm',
  'balanced': 'Cân bằng',
  'relaxed': 'Thư thả',
  'relax': 'Thư thả',
  'family': 'Phù hợp gia đình',
  'budget': 'Tiết kiệm',
  'economy': 'Tiết kiệm',
  'savings': 'Tiết kiệm',
  'experience': 'Trải nghiệm',
};

class GroupPlansScreen extends StatefulWidget {
  const GroupPlansScreen({
    super.key,
    required this.group,
    required this.onOpenPlanning,
    this.onOpenReplan,
  });
  final GroupState group;
  final Future<void> Function() onOpenPlanning;
  final Future<void> Function()? onOpenReplan;

  @override
  State<GroupPlansScreen> createState() => _GroupPlansScreenState();
}

class _GroupPlansScreenState extends State<GroupPlansScreen> {
  GroupState get group => widget.group;
  final _plans = ValueNotifier<Json?>(null);
  final _working = ValueNotifier(false);
  final _keepKeys = <(String, String), String>{};
  bool _loading = false;
  bool _navigating = false;
  String? _failure;

  bool get _busy => _working.value;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _plans.dispose();
    _working.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_loading || _busy) return;
    _loading = true;
    try {
      final result = await group.repository.get(group.tripId, '/plans');
      if (mounted) {
        setState(() {
          _plans.value = result;
          _failure = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          if (error is ApiException &&
              {401, 403, 404}.contains(error.statusCode)) {
            _plans.value = null;
          }
          _failure = groupError(error);
        });
      }
    } finally {
      _loading = false;
    }
  }

  Future<void> _poll() async {
    await Future.wait([group.refresh(), _refresh()]);
  }

  Future<void> _choose(Json round, Json alternative, bool selected) async {
    if (_busy || !group.canEdit) return;
    _working.value = true;
    try {
      final result = await group.repository.put(
        group.tripId,
        '/plans/${round['id']}/vote',
        {'alternative_id': selected ? null : alternative['id']},
      );
      if (mounted) {
        setState(() {
          _plans.value = result;
          _failure = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _failure = groupError(error));
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(groupError(error))));
      }
    } finally {
      if (mounted) _working.value = false;
    }
  }

  Future<bool> _accept(Json alternative, BuildContext confirmContext) async {
    if (_busy || !group.canEdit || !group.isLeader) return false;
    final agreed = await confirmGroupAction(
      confirmContext,
      title: 'Chốt lịch cho cả nhóm?',
      description:
          'Cả nhóm sẽ xem lịch mới và nhận cập nhật trong cuộc trò chuyện.',
      action: 'Chốt lịch',
    );
    if (!agreed || !mounted || _busy || !group.canEdit || !group.isLeader) {
      return false;
    }
    _working.value = true;
    try {
      await group.repository.acceptPlan(textField(alternative, 'id'));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã chốt lịch cho cả nhóm.')),
        );
      }
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(groupError(error))));
      }
      return false;
    } finally {
      if (mounted) {
        _working.value = false;
        await _refresh();
      }
    }
  }

  Future<void> _openPlanner(Future<void> Function() open) async {
    if (_navigating || _busy) return;
    _navigating = true;
    try {
      await open();
      if (mounted) await _refresh();
    } catch (error) {
      if (mounted) setState(() => _failure = groupError(error));
    } finally {
      _navigating = false;
    }
  }

  Future<void> _keepPlace(
    String roundId,
    String poiId,
    String name,
    BuildContext detailContext,
  ) async {
    if (_busy || !group.isLeader || !group.canEdit) return;
    _working.value = true;
    try {
      final confirmed = await confirmGroupAction(
        detailContext,
        title: 'Giữ $name trong yêu cầu?',
        description:
            'Các phương án sẽ được tính lại để cả nhóm xem và bình chọn.',
        action: 'Tạo lại phương án',
      );
      if (!confirmed || !mounted || !group.isLeader || !group.canEdit) return;
      await group.repository.keepPlanPlace(
        group.tripId,
        roundId,
        poiId,
        _keepKeys.putIfAbsent((roundId, poiId), CorrelationId.create),
      );
      if (detailContext.mounted &&
          ModalRoute.of(detailContext)?.isCurrent == true) {
        Navigator.pop(detailContext);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(groupError(error))));
      }
    } finally {
      if (mounted) {
        _working.value = false;
        await _refresh();
      }
    }
  }

  Future<void> _details(
    Json plan, {
    required String title,
    required bool active,
  }) async {
    if (_navigating) return;
    _navigating = true;
    final id = textField(plan, 'id');
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => GroupPolling(
            onRefresh: _poll,
            hasFailure: () => _failure != null || group.failure != null,
            child: ListenableBuilder(
              listenable: Listenable.merge([group, _plans, _working]),
              builder: (detailContext, _) {
                if (group.detail == null && group.failure != null) {
                  return Scaffold(
                    appBar: AppBar(title: Text(title)),
                    body: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: GroupProblem(
                          message: group.failure!,
                          onRetry: _poll,
                        ),
                      ),
                    ),
                  );
                }
                final round = jsonObject(_plans.value?['round']);
                final current = active
                    ? jsonObject(_plans.value?['active'])
                    : jsonObjects(round['alternatives'])
                          .where((item) => item['id'] == id)
                          .firstOrNull;
                if (current == null || current['id'] != id) {
                  return Scaffold(
                    appBar: AppBar(title: Text(title)),
                    body: const SafeArea(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Lịch này đã thay đổi. Quay lại để xem lịch mới.',
                        ),
                      ),
                    ),
                  );
                }
                final chosen = round['my_vote'] == id;
                return _GroupPlanDetail(
                  group: group,
                  plan: current,
                  title: title,
                  active: active,
                  chosen: chosen,
                  onKeepPlace:
                      active || !group.isLeader || !group.canEdit || _busy
                      ? null
                      : (poiId, name) => _keepPlace(
                          textField(round, 'id'),
                          poiId,
                          name,
                          detailContext,
                        ),
                  onVote: active || !group.canEdit || _busy
                      ? null
                      : () => _choose(round, current, chosen),
                  onAccept: active || !group.isLeader || !group.canEdit || _busy
                      ? null
                      : () async {
                          final accepted = await _accept(
                            current,
                            detailContext,
                          );
                          if (accepted &&
                              detailContext.mounted &&
                              ModalRoute.of(detailContext)?.isCurrent == true) {
                            Navigator.of(detailContext).pop();
                          }
                        },
                );
              },
            ),
          ),
        ),
      );
    } finally {
      _navigating = false;
    }
  }

  @override
  Widget build(BuildContext context) => GroupPolling(
    onRefresh: _poll,
    hasFailure: () => _failure != null || group.failure != null,
    child: ListenableBuilder(
      listenable: Listenable.merge([group, _working]),
      builder: (context, _) => _content(context),
    ),
  );

  Widget _content(BuildContext context) {
    if (group.detail == null && group.failure != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Lịch của nhóm')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: GroupProblem(message: group.failure!, onRetry: _poll),
          ),
        ),
      );
    }
    final current = jsonObject(_plans.value?['active']);
    final round = jsonObject(_plans.value?['round']);
    final alternatives = jsonObjects(round['alternatives']);
    final chosen = round['my_vote'];
    final isLeader = group.isLeader && group.canEdit;
    final unavailable = _plans.value == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Lịch của nhóm')),
      body: SafeArea(
        bottom: false,
        child: unavailable && _failure == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  children: [
                    if (_failure case String failure)
                      GroupProblem(message: failure, onRetry: _refresh),
                    if (!unavailable) ...[
                      const SectionHeader(title: 'Lịch đang dùng'),
                      const SizedBox(height: 10),
                    ],
                    if (current.isEmpty && !unavailable)
                      SurfaceCard(
                        color: AppColors.surfaceLow,
                        padding: const EdgeInsets.all(18),
                        child: const GroupStatus(
                          icon: Icons.event_note_outlined,
                          text: 'Nhóm trưởng chưa chốt lịch cho chuyến này.',
                        ),
                      )
                    else if (current.isNotEmpty)
                      SurfaceCard(
                        elevated: true,
                        radius: 18,
                        borderColor: AppColors.success.withValues(alpha: 0.35),
                        padding: EdgeInsets.zero,
                        child: GroupedActionRow(
                          key: const Key('open-group-active-plan'),
                          icon: Icons.event_available_rounded,
                          iconBackground: AppColors.successSoft,
                          iconColor: AppColors.success,
                          title: 'Lịch đã chốt',
                          subtitle:
                              '${jsonObjects(current['activities']).length} hoạt động · Chạm để xem lịch chi tiết',
                          trailing: const StatusPill(
                            label: 'Đang dùng',
                            background: AppColors.successSoft,
                            foreground: AppColors.success,
                          ),
                          onTap: () => _details(
                            current,
                            title: 'Lịch đã chốt',
                            active: true,
                          ),
                        ),
                      ),
                    if (alternatives.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      const SectionHeader(
                        title: 'Phương án để góp ý',
                        subtitle: 'Mỗi người có một lượt chọn. Nhóm trưởng chốt lịch sau khi xem góp ý.',
                      ),
                      const SizedBox(height: 10),
                      for (final alternative in alternatives) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _PlanOption(
                            plan: alternative,
                            voterCount: group.members
                                .where((member) => member['is_guest'] != true)
                                .length,
                            chosen: alternative['id'] == chosen,
                            onOpen: () => _details(
                              alternative,
                              title: _planName(alternative),
                              active: false,
                            ),
                            onVote: _busy || !group.canEdit
                                ? null
                                : () => _choose(
                                    round,
                                    alternative,
                                    alternative['id'] == chosen,
                                  ),
                            onAccept: !isLeader || _busy
                                ? null
                                : () => _accept(alternative, context),
                          ),
                        ),
                      ],
                    ] else if (round['status'] == 'running') ...[
                      const SizedBox(height: 20),
                      const SurfaceCard(
                        padding: EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            LinearProgressIndicator(),
                            SizedBox(height: 10),
                            Text('Đang tạo phương án cho cả nhóm…'),
                          ],
                        ),
                      ),
                    ] else if (round['status'] == 'failed') ...[
                      const SizedBox(height: 20),
                      const SurfaceCard(
                        color: AppColors.warningSoft,
                        padding: EdgeInsets.all(14),
                        child: GroupStatus(
                          icon: Icons.info_outline_rounded,
                          text: 'Chưa có phương án phù hợp. Nhóm trưởng có thể điều chỉnh điều kiện hoặc giờ đi rồi thử lại.',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      ),
      bottomNavigationBar: !isLeader || unavailable
          ? null
          : GroupActions(
              children: [
                if (current.isNotEmpty) ...[
                  FilledButton.icon(
                    key: const Key('open-group-replan'),
                    onPressed: _busy
                        ? null
                        : () => _openPlanner(
                            widget.onOpenReplan ?? widget.onOpenPlanning,
                          ),
                    icon: const Icon(Icons.edit_calendar_outlined),
                    label: const Text('Đổi kế hoạch'),
                  ),
                  OutlinedButton(
                    key: const Key('open-group-planner'),
                    onPressed: _busy
                        ? null
                        : () => _openPlanner(widget.onOpenPlanning),
                    child: const Text('Lập lịch mới'),
                  ),
                ] else
                  FilledButton.icon(
                    key: const Key('open-group-planner'),
                    onPressed: _busy
                        ? null
                        : () => _openPlanner(widget.onOpenPlanning),
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: const Text('Lập lịch cho nhóm'),
                  ),
              ],
            ),
    );
  }
}

String _planName(Json plan) {
  final profile = textField(plan, 'profile');
  final rank = integerField(plan, 'rank');
  return _profiles[profile] ??
      (rank > 0 ? 'Phương án $rank' : 'Phương án gợi ý');
}

String _distance(Json plan) =>
    '${((plan['total_km'] as num?) ?? 0).toStringAsFixed(1).replaceAll('.', ',')} km';

class _PlanOption extends StatelessWidget {
  const _PlanOption({
    required this.plan,
    required this.voterCount,
    required this.chosen,
    required this.onOpen,
    this.onVote,
    this.onAccept,
  });
  final Json plan;
  final int voterCount;
  final bool chosen;
  final VoidCallback onOpen;
  final VoidCallback? onVote;
  final VoidCallback? onAccept;

  @override
  Widget build(BuildContext context) {
    final id = textField(plan, 'id');
    final activities = jsonObjects(plan['activities']);
    final costs = integerField(plan, 'total_cost_vnd');
    final votes = integerField(plan, 'vote_count');
    return SurfaceCard(
      borderColor: chosen ? AppColors.primary : AppColors.outlineStrong,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: ValueKey('open-group-alternative-$id'),
            borderRadius: BorderRadius.circular(12),
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _planName(plan),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            StatusPill(
                              icon: Icons.place_outlined,
                              label: '${activities.length} hoạt động',
                              background: AppColors.surfaceLow,
                              foreground: AppColors.muted,
                            ),
                            StatusPill(
                              icon: Icons.route_outlined,
                              label: _distance(plan),
                              background: AppColors.surfaceLow,
                              foreground: AppColors.muted,
                            ),
                            StatusPill(
                              icon: Icons.payments_outlined,
                              label: 'Dự kiến ${moneyVnd(costs)}',
                              background: AppColors.surfaceLow,
                              foreground: AppColors.ink,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.subtle,
                  ),
                ],
              ),
            ),
          ),
          if (voterCount > 0 && votes <= voterCount) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: votes / voterCount,
              minHeight: 6,
              borderRadius: BorderRadius.circular(6),
              semanticsLabel: '$votes/$voterCount phiếu bình chọn',
            ),
          ],
          const SizedBox(height: 10),
          _PlanActions(
            id: id,
            count: votes,
            chosen: chosen,
            onVote: onVote,
            onAccept: onAccept,
          ),
        ],
      ),
    );
  }
}

class _PlanActions extends StatelessWidget {
  const _PlanActions({
    required this.id,
    required this.count,
    required this.chosen,
    required this.onVote,
    required this.onAccept,
    this.detail = false,
  });

  final String id;
  final int count;
  final bool chosen;
  final VoidCallback? onVote;
  final VoidCallback? onAccept;
  final bool detail;

  @override
  Widget build(BuildContext context) {
    final scope = detail ? 'group-detail' : 'group';
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        OutlinedButton.icon(
          key: ValueKey('vote-$scope-alternative-$id'),
          onPressed: onVote,
          icon: Icon(
            chosen ? Icons.check_circle : Icons.how_to_vote_outlined,
            size: 18,
          ),
          label: Text(chosen ? 'Đã chọn · $count' : 'Bình chọn · $count'),
        ),
        if (onAccept != null)
          TextButton(
            key: ValueKey('accept-$scope-alternative-$id'),
            onPressed: onAccept,
            child: const Text('Chốt lịch này'),
          ),
      ],
    );
  }
}

class _GroupPlanDetail extends StatelessWidget {
  const _GroupPlanDetail({
    required this.group,
    required this.plan,
    required this.title,
    required this.active,
    required this.chosen,
    this.onVote,
    this.onAccept,
    this.onKeepPlace,
  });
  final GroupState group;
  final Json plan;
  final String title;
  final bool active;
  final bool chosen;
  final VoidCallback? onVote;
  final VoidCallback? onAccept;
  final void Function(String poiId, String name)? onKeepPlace;

  String? _prioritySummary(String key, String label) {
    final ids = (plan[key] as List?)?.whereType<String>().toSet();
    if (ids == null || ids.isEmpty) return null;
    final namesByPoi = <String, String>{
      for (final item in jsonObjects(group.detail?['suggestions']))
        textField(item, 'poi_id'): textField(item, 'title'),
      for (final activity in jsonObjects(plan['activities']))
        if (textField(activity, 'name').isNotEmpty)
          textField(activity, 'poi_id'): textField(activity, 'name'),
    };
    final names = ids
        .map((id) => namesByPoi[id])
        .whereType<String>()
        .where((name) => name.isNotEmpty)
        .toSet();
    return names.length == ids.length
        ? '$label · ${names.join(', ')}'
        : '$label · ${ids.length} địa điểm${names.isEmpty ? '' : ' (${names.join(', ')})'}';
  }

  Future<void> _onMap(BuildContext context, int day, List<Json> points) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _GroupRouteScreen(
          group: group,
          title: title,
          id: textField(plan, 'id'),
          day: day,
          points: points,
          active: active,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = PlanAlternative.fromJson(plan);
    final activities = jsonObjects(plan['activities']);
    final days = <int, List<Json>>{};
    for (final activity in activities) {
      final day = math.max(1, integerField(activity, 'day'));
      days.putIfAbsent(day, () => []).add(activity);
    }
    final dated = days.keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text(
              '${activities.length} hoạt động',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text(
              '${_distance(plan)} · Dự kiến ${moneyVnd(integerField(plan, 'total_cost_vnd'))}',
            ),
            if (_prioritySummary('priority_matches', 'Đã xếp theo ưu tiên')
                case final priority?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(priority),
              ),
            if (_prioritySummary(
                  'priority_unmatched',
                  'Chưa xếp được điểm ưu tiên',
                )
                case final priority?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(priority),
              ),
            const SizedBox(height: 12),
            if (!active)
              _PlanActions(
                id: textField(plan, 'id'),
                count: integerField(plan, 'vote_count'),
                chosen: chosen,
                onVote: onVote,
                onAccept: onAccept,
                detail: true,
              ),
            PlanMetadata(plan: result),
            for (final conflict in result.mustVisitConflicts)
              if (conflict['poi_id'] case final String id)
                if (!result.mustVisitOverride.contains(id)) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Chưa xếp ${conflict['name'] ?? 'điểm này'} theo cài đặt chuyến đi.',
                  ),
                  if (conflict['can_override'] == true && onKeepPlace != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        key: ValueKey('keep-group-place-$id'),
                        onPressed: () => onKeepPlace!(
                          id,
                          conflict['name']?.toString() ?? 'điểm này',
                        ),
                        child: const Text('Giữ điểm này'),
                      ),
                    ),
                ],
            for (final day in dated) ...[
              const SizedBox(height: 18),
              SectionHeader(
                title:
                    'Ngày $day${textField(days[day]!.first, 'date').isEmpty ? '' : ' · ${groupDate(textField(days[day]!.first, 'date'))}'}',
                trailing: StatusPill(
                  label: '${days[day]!.length} điểm',
                  background: AppColors.surfaceLow,
                  foreground: AppColors.muted,
                ),
              ),
              const SizedBox(height: 10),
              for (final (idx, activity) in days[day]!.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SurfaceCard(
                    elevated: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: switch (activity['status']) {
                              'completed' => AppColors.success,
                              'skipped' => AppColors.subtle,
                              _ => AppColors.primary,
                            },
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: switch (activity['status']) {
                            'completed' => const Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                            'skipped' => const Icon(
                              Icons.remove_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                            _ => Text(
                              '${idx + 1}',
                              style: AppTheme.numeric(
                                const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          },
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${groupClock(textField(activity, 'start'))} – ${groupClock(textField(activity, 'end'))}${switch (activity['status']) {
                                  'completed' => ' · Đã đi',
                                  'skipped' => ' · Đã bỏ qua',
                                  _ => '',
                                }}',
                                style: AppTheme.numeric(
                                  Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: switch (activity['status']) {
                                          'completed' => AppColors.success,
                                          'skipped' => AppColors.subtle,
                                          _ => AppColors.primary,
                                        },
                                      ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                textField(activity, 'name'),
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontSize: 14.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (days[day]!
                  .where((point) => point['status'] != 'skipped')
                  .any(
                    (point) =>
                        point['poi_id'] != null ||
                        (point['lat'] != null && point['lon'] != null),
                  ))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: OutlinedButton.icon(
                    key: ValueKey('open-group-route-$day'),
                    onPressed: () => _onMap(context, day, days[day]!),
                    icon: const Icon(Icons.map_outlined, size: 18),
                    label: const Text('Xem trên bản đồ'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GroupRouteScreen extends StatefulWidget {
  const _GroupRouteScreen({
    required this.group,
    required this.title,
    required this.id,
    required this.day,
    required this.points,
    required this.active,
  });

  final GroupState group;
  final String title;
  final String id;
  final int day;
  final List<Json> points;
  final bool active;

  @override
  State<_GroupRouteScreen> createState() => _GroupRouteScreenState();
}

class _GroupRouteScreenState extends State<_GroupRouteScreen> {
  late var _map = _load();

  void _retry() {
    setState(() {
      _map = _load();
    });
  }

  int _minutes(String value) {
    final parts = value.split(':');
    if (parts.length < 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }

  Future<MapStop?> _point(Json point, int index) async {
    final poi = textField(point, 'poi_id');
    final start = groupClock(textField(point, 'start'));
    final end = groupClock(textField(point, 'end'));
    var lat = (point['lat'] as num?)?.toDouble();
    var lon = (point['lon'] as num?)?.toDouble();
    var name = textField(point, 'name');
    if ((lat == null || lon == null) && poi.isNotEmpty) {
      try {
        final place = await widget.group.repository.place(poi);
        lat = place.latitude;
        lon = place.longitude;
        if (name.isEmpty) name = place.name;
      } catch (_) {
        return null;
      }
    }
    if (lat == null || lon == null) return null;
    final stop = MapStop(
      id: textField(point, 'id').isEmpty
          ? 'group-stop-$index'
          : textField(point, 'id'),
      title: name,
      subtitle: '',
      time: start,
      durationMinutes: math.max(0, _minutes(end) - _minutes(start)),
      latitude: lat,
      longitude: lon,
      icon: Icons.place_outlined,
      color: AppColors.primary,
    );
    return stop.hasLocation ? stop : null;
  }

  Future<(List<MapStop>, RoutePreviewData, bool)> _load() async {
    final group = widget.group;
    final actionable = widget.points
        .where((point) => point['status'] != 'skipped')
        .toList();
    final stops = (await Future.wait(
      actionable.indexed.map((entry) => _point(entry.$2, entry.$1)),
    )).whereType<MapStop>().toList();
    if (stops.length >= 2) {
      try {
        final map = await group.repository.post(group.tripId, '/plans/route', {
          'plan_id': widget.id,
          'day': widget.day,
        });
        final preview = RoutePreviewData.fromJson(map);
        if (preview.geometry.isNotEmpty) {
          return (stops, preview, stops.length != actionable.length);
        }
      } catch (_) {
        // The known points still support a visibly approximate connection.
      }
    }
    return (
      stops,
      RoutePreviewData(
        source: 'catalog',
        isRealRoute: false,
        distanceM: 0,
        durationS: 0,
        quality: stops.length < 2 ? 'unavailable' : 'interpolated',
        geometry: stops.length < 2
            ? const []
            : [
                for (final stop in stops) [stop.longitude, stop.latitude],
              ],
      ),
      stops.length >= 2 || stops.length != actionable.length,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: FutureBuilder<(List<MapStop>, RoutePreviewData, bool)>(
        future: _map,
        builder: (context, snapshot) {
          final map = snapshot.data;
          if (snapshot.connectionState == ConnectionState.done &&
              map != null &&
              map.$1.isNotEmpty) {
            final screen = MapScreen(
              stops: map.$1,
              planRevision: 0,
              routePreview: map.$2,
              tripTitle: widget.title,
              isDraft: !widget.active,
              onOpenItinerary: () => Navigator.pop(context),
            );
            if (!map.$3) return screen;
            return Column(
              children: [
                GroupProblem(
                  message: 'Chưa tải đủ tuyến đường. Bản đồ đang hiển thị các điểm đã có dữ liệu.',
                  onRetry: _retry,
                ),
                Expanded(child: screen),
              ],
            );
          }
          return Column(
            children: [
              AppBar(title: Text(widget.title)),
              Expanded(
                child: snapshot.connectionState == ConnectionState.done
                    ? ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          GroupProblem(
                            message: 'Chưa tải được bản đồ.',
                            onRetry: _retry,
                          ),
                        ],
                      )
                    : const Center(
                        child: CircularProgressIndicator(
                          semanticsLabel: 'Đang tải bản đồ',
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
