import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../shared/widgets/ai_assistant_chat.dart';
import '../../../shared/widgets/app_alerts.dart';
import '../../../shared/widgets/mvp3_components.dart';

import '../../../core/networking/api_client.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';
import '../data/group_repository.dart';
import 'group_chat_screen.dart';
import 'group_banner.dart';
import 'group_expenses_screen.dart';
import 'group_people_screen.dart';
import 'group_plans_screen.dart';
import 'group_shared.dart';
import 'group_suggestions_screen.dart';

class GroupTripsScreen extends StatefulWidget {
  const GroupTripsScreen({
    super.key,
    required this.api,
    required this.ownedTrips,
    required this.openPlanning,
    this.openReplan,
    this.createTrip,
    this.editTrip,
    this.onGroupEnabled,
    this.onTripDeleted,
    this.openExpensesOnSelection = false,
    this.sample = false,
    this.onSignIn,
  });

  final ApiClient api;
  final List<Trip> ownedTrips;
  final Future<void> Function(String tripId) openPlanning;
  final Future<void> Function(String tripId)? openReplan;
  final Future<Trip?> Function()? createTrip;
  final Future<void> Function(String tripId)? editTrip;
  final void Function(String tripId)? onGroupEnabled;
  final Future<void> Function(String tripId)? onTripDeleted;
  final bool openExpensesOnSelection;
  final bool sample;
  final VoidCallback? onSignIn;

  @override
  State<GroupTripsScreen> createState() => _GroupTripsScreenState();
}

class _GroupTripsScreenState extends State<GroupTripsScreen> {
  late final _repository = GroupRepository(widget.api);
  late Future<List<Json>> _groups = _repository.list();
  bool _opening = false;

  Future<void> _refresh() async {
    final groups = _repository.list();
    setState(() {
      _groups = groups;
    });
    try {
      await groups;
    } catch (_) {
      // FutureBuilder presents the load error.
    }
  }

  Future<void> _open(String tripId, [Json? initial]) async {
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GroupTripScreen(
          repository: _repository,
          tripId: tripId,
          initial: initial,
          onSignIn: widget.onSignIn,
          openExpensesOnStart: widget.openExpensesOnSelection,
          onOpenPlanning: () => widget.openPlanning(tripId),
          onOpenReplan: widget.openReplan == null
              ? null
              : () => widget.openReplan!(tripId),
          onEditTrip: widget.editTrip == null
              ? null
              : () => widget.editTrip!(tripId),
          onTripDeleted: widget.onTripDeleted == null
              ? null
              : () => widget.onTripDeleted!(tripId),
        ),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _openGuarded(Future<void> Function() open) async {
    if (!mounted || _opening) return;
    setState(() => _opening = true);
    try {
      await open();
    } catch (error) {
      if (mounted) showAppError(context, groupError(error));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _enable(Trip trip) async {
    final group = await _repository.enable(trip.id);
    widget.onGroupEnabled?.call(trip.id);
    if (mounted) {
      showAppSuccess(context, 'Đã bật không gian nhóm cho "${trip.title}".');
      await _open(trip.id, group);
    }
  }

  Future<void> _create() async {
    final trip = await widget.createTrip?.call();
    if (trip != null && mounted) await _enable(trip);
  }

  Future<void> _convert(List<Json> groups) async {
    final grouped = groups.map((group) => group['trip_id']).toSet();
    final trips = widget.ownedTrips
        .where(
          (trip) => trip.status == 'available' && !grouped.contains(trip.id),
        )
        .toList();
    if (trips.isEmpty) {
      showAppInfo(context, 'Chưa có chuyến cá nhân để chuyển sang đi nhóm.');
      return;
    }
    final trip = await Navigator.of(context).push<Trip>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Chọn chuyến đã tạo')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Khi có người tham gia, họ sẽ xem được lịch và góp ý cho chuyến này.',
                  ),
                ),
                for (final trip in trips)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.route_outlined),
                    title: Text(trip.title),
                    subtitle: Text(groupDate(isoDate(trip.startDate))),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.pop(context, trip),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (trip == null || !mounted) return;
    final confirmed = await confirmGroupAction(
      context,
      title: 'Chuyển sang chuyến đi nhóm?',
      description:
          'Chuyến "${trip.title}" sẽ mở không gian mời bạn bè, góp ý lịch trình và chia chi phí chung.',
      action: 'Chuyển sang nhóm',
    );
    if (confirmed && mounted) await _enable(trip);
  }

  Future<void> _join() async {
    final group = await Navigator.of(context).push<Json>(
      MaterialPageRoute(builder: (_) => _JoinGroup(repository: _repository)),
    );
    if (group != null && mounted) {
      await _open(textField(group, 'trip_id'), group);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Json>>(
    future: _groups,
    builder: (context, snapshot) {
      final groups = snapshot.data ?? const [];
      final canCreate = widget.createTrip != null;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Chuyến đi nhóm'),
          actions: [
            IconButton(
              onPressed: _refresh,
              tooltip: 'Tải lại chuyến nhóm',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (snapshot.connectionState == ConnectionState.waiting)
                  const LinearProgressIndicator(),
                if (snapshot.hasError)
                  GroupProblem(
                    message: groupError(snapshot.error!),
                    onRetry: _refresh,
                  )
                else if (groups.isEmpty &&
                    snapshot.connectionState == ConnectionState.done) ...[
                  const SizedBox(height: 30),
                  Icon(
                    Icons.groups_outlined,
                    size: 44,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Cùng lên đường',
                    style: Theme.of(context).textTheme.headlineMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Tạo chuyến để mời bạn bè hoặc nhập mã mời bạn đã nhận.',
                    textAlign: TextAlign.center,
                  ),
                ],
                for (final trip in groups)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: GroupBanner(
                      key: ValueKey("open-group-${trip['trip_id']}"),
                      trip: trip,
                      repository: _repository,
                      subtitle:
                          '${groupDateRange(trip)} · ${_partySize(trip)} người đi · ${groupRole(trip)}',
                      onTap: _opening
                          ? null
                          : () => _openGuarded(
                              () => _open(textField(trip, 'trip_id')),
                            ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: widget.sample
            ? null
            : GroupActions(
                children: [
                  FilledButton.icon(
                    key: const Key('create-group-trip'),
                    onPressed: _opening
                        ? null
                        : canCreate
                        ? () => _openGuarded(_create)
                        : () => _openGuarded(() => _convert(groups)),
                    icon: const Icon(Icons.add),
                    label: Text(
                      canCreate ? 'Tạo chuyến nhóm' : 'Dùng chuyến đã tạo',
                    ),
                  ),
                  OutlinedButton(
                    key: const Key('join-group-trip'),
                    onPressed: _opening ? null : () => _openGuarded(_join),
                    child: const Text('Nhập mã tham gia'),
                  ),
                  if (canCreate &&
                      widget.ownedTrips.any(
                        (trip) =>
                            trip.status == 'available' &&
                            !groups.any((g) => g['trip_id'] == trip.id),
                      ))
                    TextButton(
                      onPressed: _opening
                          ? null
                          : () => _openGuarded(() => _convert(groups)),
                      child: const Text('Dùng chuyến cá nhân đã tạo'),
                    ),
                ],
              ),
      );
    },
  );
}

class _JoinGroup extends StatefulWidget {
  const _JoinGroup({required this.repository});
  final GroupRepository repository;

  @override
  State<_JoinGroup> createState() => _JoinGroupState();
}

class _JoinGroupState extends State<_JoinGroup> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final group = await widget.repository.join(
        _code.text.trim(),
        _name.text.trim(),
      );
      if (mounted) Navigator.pop(context, group);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = groupError(error);
        });
      }
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tham gia chuyến nhóm')),
    body: SafeArea(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text('Dán mã do nhóm trưởng gửi cho bạn.'),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('group-invite-code'),
              controller: _code,
              decoration: const InputDecoration(labelText: 'Mã mời'),
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
              validator: (value) => switch (value?.trim().length ?? 0) {
                0 => 'Nhập mã mời.',
                < 16 || > 128 => 'Mã mời phải dài từ 16 đến 128 ký tự.',
                _ => null,
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _name,
              maxLength: 80,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Tên hiển thị (tùy chọn)',
                helperText: 'Tên này sẽ hiện với thành viên trong chuyến.',
              ),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 10),
              AppInlineAlert(
                message: error,
                onDismiss: () => setState(() => _error = null),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('submit-group-join'),
              onPressed: _busy ? null : _submit,
              child: Text(_busy ? 'Đang tham gia…' : 'Tham gia chuyến'),
            ),
          ],
        ),
      ),
    ),
  );
}

class GroupTripScreen extends StatefulWidget {
  const GroupTripScreen({
    super.key,
    required this.repository,
    required this.tripId,
    required this.onOpenPlanning,
    this.onOpenReplan,
    this.onEditTrip,
    this.onTripDeleted,
    this.initial,
    this.onSignIn,
    this.openExpensesOnStart = false,
  });

  final GroupRepository repository;
  final String tripId;
  final Future<void> Function() onOpenPlanning;
  final Future<void> Function()? onOpenReplan;
  final Future<void> Function()? onEditTrip;
  final Future<void> Function()? onTripDeleted;
  final Json? initial;
  final VoidCallback? onSignIn;
  final bool openExpensesOnStart;

  @override
  State<GroupTripScreen> createState() => _GroupTripScreenState();
}

class _GroupTripScreenState extends State<GroupTripScreen> {
  late final _group = GroupState(
    widget.repository,
    widget.tripId,
    widget.initial,
  );
  Json? _plans;
  bool _readingPlans = false;
  bool _childOpen = false;
  bool _chatPlansOpen = false;
  bool _plansFailed = false;
  bool _mutatingLifecycle = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    if (widget.openExpensesOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_open(GroupExpensesScreen(group: _group)));
      });
    }
  }

  Future<void> _refresh() async {
    if (_readingPlans || _mutatingLifecycle) return;
    _readingPlans = true;
    try {
      await _group.refresh();
      if (_group.detail != null) {
        final result = await widget.repository.get(widget.tripId, '/plans');
        _plansFailed = false;
        if (mounted) setState(() => _plans = result);
      } else if (mounted) {
        setState(() => _plans = null);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _plansFailed = true);
      } else {
        _plansFailed = true;
      }
    } finally {
      _readingPlans = false;
    }
  }

  bool _voting = false;
  Future<void> _sampleVote(Json round, Json plan) async {
    if (_voting) return;
    _voting = true;
    try {
      final result = await widget.repository.put(
        widget.tripId,
        '/plans/${round['id']}/vote',
        {'alternative_id': round['my_vote'] == plan['id'] ? null : plan['id']},
      );
      if (mounted) setState(() => _plans = result);
    } catch (error) {
      if (mounted) showAppError(context, groupError(error));
    } finally {
      _voting = false;
    }
  }

  Future<void> _open(Widget child) async {
    if (_childOpen) return;
    _childOpen = true;
    try {
      final leftGroup = await Navigator.of(context)
          .push<bool>(MaterialPageRoute(builder: (_) => child));
      if (!mounted) return;
      if (leftGroup == true) {
        Navigator.pop(context);
      } else {
        await _refresh();
      }
    } finally {
      _childOpen = false;
    }
  }

  GroupPlansScreen _plansScreen() => GroupPlansScreen(
    group: _group,
    onOpenPlanning: widget.onOpenPlanning,
    onOpenReplan: widget.onOpenReplan,
  );

  Future<void> _openPlansFromChat() async {
    if (_chatPlansOpen) return;
    _chatPlansOpen = true;
    try {
      await Navigator.of(context)
          .push<void>(MaterialPageRoute(builder: (_) => _plansScreen()));
    } finally {
      _chatPlansOpen = false;
    }
  }

  Future<void> _editTrip() async {
    if (_childOpen || _mutatingLifecycle) return;
    _childOpen = true;
    try {
      await widget.onEditTrip?.call();
      if (mounted) await _refresh();
    } catch (error) {
      if (mounted) showAppError(context, groupError(error));
    } finally {
      _childOpen = false;
    }
  }

  Future<void> _deleteGroup() async {
    final detail = _group.detail;
    if (_mutatingLifecycle ||
        _childOpen ||
        detail == null ||
        !_group.isLeader ||
        detail['sample'] == true) {
      return;
    }
    final title = textField(detail, 'title');
    final confirmed = await confirmGroupAction(
      context,
      title: 'Xóa chuyến nhóm?',
      description:
          'Chuyến "${title.isEmpty ? 'nhóm này' : title}" sẽ biến mất khỏi danh sách của tất cả thành viên và chuyển vào Kho lưu trữ của bạn (có thể khôi phục thành chuyến cá nhân trong 30 ngày hoặc xóa vĩnh viễn). Khi khôi phục, thành viên, tin nhắn, quỹ và chi tiêu chung của nhóm sẽ không còn.',
      action: 'Xóa chuyến nhóm',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _mutatingLifecycle = true);
    try {
      await widget.repository.deleteGroup(widget.tripId);
      AiChatHistory.instance.clear(widget.tripId);
      await widget.onTripDeleted?.call();
      if (!mounted) return;
      showAppSuccess(context, 'Đã xóa chuyến nhóm và chuyển vào Kho lưu trữ.');
      Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() => _mutatingLifecycle = false);
        showAppError(context, groupError(error));
      }
    }
  }

  Future<void> _leaveGroup() async {
    final detail = _group.detail;
    final memberId = _group.memberId;
    if (_mutatingLifecycle ||
        _childOpen ||
        detail == null ||
        _group.isLeader ||
        memberId.isEmpty ||
        detail['sample'] == true) {
      return;
    }
    final confirmed = await confirmGroupAction(
      context,
      title: 'Rời khỏi nhóm?',
      description: 'Bạn sẽ không còn xem được lịch trình, trò chuyện và không gian của nhóm này. Các khoản chia chi phí đã ghi vẫn được giữ nguyên.',
      action: 'Rời nhóm',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _mutatingLifecycle = true);
    try {
      await widget.repository.delete(widget.tripId, '/members/$memberId');
      if (!mounted) return;
      showAppSuccess(context, 'Bạn đã rời khỏi chuyến nhóm.');
      Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() => _mutatingLifecycle = false);
        showAppError(context, groupError(error));
      }
    }
  }

  @override
  void dispose() {
    _group.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GroupPolling(
    onRefresh: _refresh,
    hasFailure: () => _plansFailed || _group.failure != null,
    child: ListenableBuilder(
      listenable: _group,
      builder: (context, _) {
        final detail = _group.detail;
        final round = jsonObject(_plans?['round']);
        final options = jsonObjects(round['alternatives']).length;
        final active = jsonObject(_plans?['active']);
        return Scaffold(
          backgroundColor: context.mvp3.paper,
          appBar: AppBar(
            title: const Text('Chuyến nhóm'),
            actions: [
              if (widget.onSignIn != null)
                TextButton(
                  onPressed: widget.onSignIn,
                  child: const Text('Đăng nhập'),
                ),
              if (detail != null &&
                  detail['sample'] != true &&
                  (_group.isLeader || _group.memberId.isNotEmpty))
                PopupMenuButton<String>(
                  key: const Key('group-trip-menu'),
                  enabled: !_mutatingLifecycle,
                  tooltip: 'Tùy chọn chuyến nhóm',
                  onSelected: (value) {
                    if (value == 'edit') {
                      unawaited(_editTrip());
                    } else if (value == 'delete') {
                      unawaited(_deleteGroup());
                    } else if (value == 'leave') {
                      unawaited(_leaveGroup());
                    }
                  },
                  itemBuilder: (context) => [
                    if (_group.isLeader &&
                        _group.canEdit &&
                        widget.onEditTrip != null)
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.settings_outlined, size: 18),
                            SizedBox(width: 10),
                            Text('Cài đặt chuyến đi'),
                          ],
                        ),
                      ),
                    if (_group.isLeader)
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: context.mvp3.error,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Xóa chuyến nhóm',
                              style: TextStyle(color: context.mvp3.error),
                            ),
                          ],
                        ),
                      )
                    else
                      PopupMenuItem(
                        value: 'leave',
                        child: Row(
                          children: [
                            Icon(
                              Icons.exit_to_app_rounded,
                              size: 18,
                              color: context.mvp3.error,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Rời nhóm',
                              style: TextStyle(color: context.mvp3.error),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
          ),
          body: SafeArea(
            child: detail == null && _group.failure == null
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                      children: [
                        if (detail?['sample'] == true)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: GroupStatus(
                              icon: Icons.visibility_outlined,
                              text: 'Chuyến đi mẫu · Tải lại trang để đặt lại',
                            ),
                          ),
                        if (_group.failure case String failure)
                          GroupProblem(message: failure, onRetry: _refresh),
                        if (_plansFailed && _group.failure == null)
                          GroupProblem(
                            message: 'Chưa tải được lịch và bình chọn của nhóm. Hãy thử lại.',
                            onRetry: _refresh,
                          ),
                        if (detail != null) ...[
                          GroupBanner(
                            trip: detail,
                            repository: widget.repository,
                            onChanged:
                                _group.canEdit &&
                                    (_group.isLeader ||
                                        detail['sample'] == true)
                                ? _refresh
                                : null,
                            subtitle:
                                '${groupDateRange(detail)} · ${_partySize(detail)} người đi · ${groupRole(detail)}',
                            memberInitials: groupInitials(_group),
                            onFacesTap: () =>
                                _open(GroupPeopleScreen(group: _group)),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            options > 0
                                ? 'Bình chọn lịch trình'
                                : active.isNotEmpty
                                ? 'Lịch chung đã chốt'
                                : 'Cùng chuẩn bị lịch',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            options > 0
                                ? detail['sample'] == true
                                      ? 'Chạm để chọn hoặc bỏ phiếu. Mỗi người có một phiếu.'
                                      : 'Xem chi tiết $options phương án trước khi chọn.'
                                : active.isNotEmpty
                                ? 'Xem các điểm dừng và lộ trình của nhóm.'
                                : _group.isLeader
                                ? 'Mời mọi người góp ý rồi tạo lịch cho cả chuyến.'
                                : 'Gửi điểm bạn muốn ghé để nhóm trưởng đưa vào lịch.',
                            style: TextStyle(color: context.mvp3.muted),
                          ),
                          const SizedBox(height: 12),
                          for (final plan in jsonObjects(round['alternatives']))
                            Mvp3VoteOptionTile(
                              label: groupPlanName(plan),
                              votes: integerField(plan, 'vote_count'),
                              fraction: voteShare(round, plan),
                              selected:
                                  round['my_vote'] != null &&
                                  round['my_vote'] == plan['id'],
                              key: ValueKey('group-option-${plan['id']}'),
                              onTap: detail['sample'] == true
                                  ? () => _sampleVote(round, plan)
                                  : () => _open(_plansScreen()),
                            ),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              key: const Key('open-group-plans'),
                              onPressed: () => _open(_plansScreen()),
                              icon: const Icon(
                                Icons.event_note_rounded,
                                size: 18,
                              ),
                              label: Text(
                                active.isNotEmpty || options > 0
                                    ? 'Xem lịch và phương án'
                                    : 'Mở lịch chung',
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          const SectionHeader(title: 'Không gian nhóm'),
                          const SizedBox(height: 10),
                          GroupedSettingsCard(
                            children: [
                              GroupedActionRow(
                                key: const ValueKey('open-group-suggestions'),
                                icon: Icons.how_to_vote_rounded,
                                iconBackground: AppColors.secondarySoft,
                                iconColor: AppColors.secondary,
                                title: 'Góp ý chuyến đi',
                                subtitle: 'Đề xuất điểm ghé và điều cần lưu ý',
                                onTap: () => _open(
                                  GroupSuggestionsScreen(group: _group),
                                ),
                              ),
                              GroupedActionRow(
                                key: const ValueKey('open-group-chat'),
                                icon: Icons.chat_bubble_rounded,
                                iconBackground: AppColors.sand,
                                iconColor: AppColors.primary,
                                title: 'Trò chuyện',
                                subtitle:
                                    'Nhắn tin, gửi điểm hẹn và xem cập nhật',
                                onTap: () => _open(
                                  GroupChatScreen(
                                    group: _group,
                                    onOpenPlans: _openPlansFromChat,
                                  ),
                                ),
                              ),
                              GroupedActionRow(
                                key: const ValueKey('open-group-expenses'),
                                icon: Icons.account_balance_wallet_rounded,
                                iconBackground: AppColors.successSoft,
                                iconColor: AppColors.success,
                                title: 'Quỹ và chi tiêu nhóm',
                                subtitle: 'Góp quỹ, ghi khoản chi và xem tiền ứng trước',
                                onTap: () =>
                                    _open(GroupExpensesScreen(group: _group)),
                              ),
                              if (_group.isLeader &&
                                  _group.canEdit &&
                                  widget.onEditTrip != null)
                                GroupedActionRow(
                                  key: const ValueKey('edit-group-trip'),
                                  icon: Icons.settings_rounded,
                                  iconBackground: AppColors.surfaceLow,
                                  iconColor: AppColors.muted,
                                  title: 'Cài đặt chuyến',
                                  subtitle: 'Ngày, giờ, số người và ngân sách của cả nhóm',
                                  onTap: _editTrip,
                                ),
                              GroupedActionRow(
                                key: const ValueKey('open-group-members'),
                                icon: Icons.groups_rounded,
                                iconBackground: const Color(0xFFF3E8FF),
                                iconColor: const Color(0xFF7E22CE),
                                title: 'Thành viên',
                                subtitle:
                                    '${_group.members.length} đã tham gia · ${_partySize(detail)} người đi',
                                onTap: () =>
                                    _open(GroupPeopleScreen(group: _group)),
                              ),
                            ],
                          ),
                          if (detail['sample'] != true &&
                              (_group.isLeader ||
                                  _group.memberId.isNotEmpty)) ...[
                            const SizedBox(height: 18),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                key: ValueKey(
                                  _group.isLeader
                                      ? 'delete-group-trip'
                                      : 'leave-group-trip',
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: context.mvp3.error,
                                  side: BorderSide(
                                    color: context.mvp3.error.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                  backgroundColor: context.mvp3.paper,
                                ),
                                onPressed: _mutatingLifecycle
                                    ? null
                                    : _group.isLeader
                                    ? _deleteGroup
                                    : _leaveGroup,
                                icon: Icon(
                                  _group.isLeader
                                      ? Icons.delete_outline_rounded
                                      : Icons.exit_to_app_rounded,
                                  size: 19,
                                ),
                                label: Text(
                                  _group.isLeader
                                      ? (_mutatingLifecycle
                                            ? 'Đang xóa chuyến…'
                                            : 'Xóa chuyến nhóm')
                                      : (_mutatingLifecycle
                                            ? 'Đang rời nhóm…'
                                            : 'Rời nhóm'),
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
      },
    ),
  );
}

int _partySize(Json group) => max(
  integerField(group, 'traveler_count'),
  integerField(group, 'attendee_count'),
);
