import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import '../../../shared/widgets/app_alerts.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../data/group_repository.dart';
import 'group_shared.dart';

class GroupPeopleScreen extends StatefulWidget {
  const GroupPeopleScreen({super.key, required this.group});
  final GroupState group;

  @override
  State<GroupPeopleScreen> createState() => _GroupPeopleScreenState();
}

class _GroupPeopleScreenState extends State<GroupPeopleScreen> {
  GroupState get group => widget.group;
  List<Json> _invites = const [];
  bool _busy = false;
  String? _inviteFailure;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    await group.refresh();
    if (!mounted || !group.isLeader) return;
    try {
      final result = await group.repository.get(group.tripId, '/invites');
      if (mounted) {
        setState(() {
          _invites = jsonObjects(result['items']);
          _inviteFailure = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _inviteFailure = groupError(error));
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) showAppError(context, groupError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _invite() => _run(() async {
    final invite = await group.repository.post(group.tripId, '/invites');
    if (!mounted) return;
    final code = textField(invite, 'code');
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Mã mời tham gia'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(
              code,
              key: const Key('created-group-invite'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            const Text(
              'Gửi mã riêng cho người bạn muốn mời. Mỗi mã dùng được một lần.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (context.mounted) {
                Navigator.pop(context);
                showAppSuccess(context, 'Đã sao chép mã mời.');
              }
            },
            child: const Text('Sao chép mã'),
          ),
        ],
      ),
    );
    if (mounted) await _refresh();
  });

  Future<void> _guest() => _run(() async {
    final form = GlobalKey<FormState>();
    String name = '';
    final existingNames = group.members
        .map((m) => textField(m, 'display_name').trim().toLowerCase())
        .where((n) => n.isNotEmpty)
        .toSet();
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Thêm người đi cùng'),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Chỉ dùng để ghi tên khách đi cùng chưa dùng ứng dụng (không gửi lời mời tài khoản). Để mời người có tài khoản xác nhận tham gia, hãy dùng "Tạo mã mời".',
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('group-guest-name'),
                maxLength: 80,
                textInputAction: TextInputAction.done,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                decoration: const InputDecoration(
                  labelText: 'Tên người đi cùng',
                ),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) return 'Nhập tên người đi cùng.';
                  if (existingNames.contains(trimmed.toLowerCase())) {
                    return 'Tên "$trimmed" đã có trong nhóm. Hãy đặt tên khác để tránh trùng.';
                  }
                  return null;
                },
                onChanged: (value) => name = value.trim(),
                onFieldSubmitted: (_) {
                  if (form.currentState?.validate() ?? false) {
                    Navigator.pop(context, name);
                  }
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState?.validate() ?? false) {
                Navigator.pop(context, name);
              }
            },
            child: const Text('Thêm người'),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    final confirmed = await confirmGroupAction(
      context,
      title: 'Xác nhận thêm khách đi cùng?',
      description:
          'Thêm "$selected" vào nhóm với vai trò khách đi cùng (chưa dùng ứng dụng)? Họ sẽ không nhận thông báo mời; bạn có thể ghi góp ý và chia chi phí thay họ.',
      action: 'Xác nhận thêm',
    );
    if (!confirmed || !mounted) return;
    group.update(
      await group.repository.post(group.tripId, '/guests', {
        'display_name': selected,
      }),
    );
    if (mounted) {
      showAppSuccess(context, 'Đã thêm khách đi cùng "$selected" vào nhóm.');
    }
  });

  Future<void> _remove(Json member) async {
    final id = textField(member, 'id');
    final leaving = id == group.memberId;
    final agreed = await confirmGroupAction(
      context,
      title: leaving ? 'Rời khỏi nhóm?' : 'Ngừng quyền tham gia?',
      description: leaving
          ? 'Bạn sẽ không còn xem được lịch trình, trò chuyện và không gian của nhóm này. Các khoản chia chi phí đã ghi vẫn được giữ nguyên.'
          : '${textField(member, 'display_name')} sẽ mất quyền tham gia. Các khoản chia đã ghi vẫn được giữ.',
      action: leaving ? 'Rời nhóm' : 'Ngừng quyền',
      destructive: true,
    );
    if (!agreed || !mounted) return;
    await _run(() async {
      await group.repository.delete(group.tripId, '/members/$id');
      if (!mounted) return;
      if (leaving) {
        showAppSuccess(context, 'Bạn đã rời khỏi chuyến nhóm.');
        Navigator.pop(context, true);
      } else {
        await _refresh();
        if (mounted) {
          showAppSuccess(
            context,
            'Đã ngừng quyền tham gia của ${textField(member, 'display_name')}.',
          );
        }
      }
    });
  }

  Future<void> _revoke(Json invite) async {
    final confirmed = await confirmGroupAction(
      context,
      title: 'Thu hồi lời mời?',
      description: 'Người đã nhận mã sẽ không thể dùng mã này để tham gia.',
      action: 'Thu hồi mã',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await _run(() async {
      await group.repository.delete(group.tripId, '/invites/${invite['id']}');
      if (mounted) {
        await _refresh();
        if (mounted) showAppSuccess(context, 'Đã thu hồi mã mời.');
      }
    });
  }

  @override
  Widget build(BuildContext context) => GroupPolling(
    onRefresh: _refresh,
    hasFailure: () => group.failure != null || _inviteFailure != null,
    child: ListenableBuilder(
      listenable: group,
      builder: (context, _) {
        final isLeader = group.isLeader;
        final active = _invites.where((invite) => invite['status'] == 'active');
        final me = group.members
            .where((person) => person['id'] == group.memberId)
            .firstOrNull;
        return Scaffold(
          backgroundColor: context.mvp3.paper,
          appBar: AppBar(title: const Text('Thành viên')),
          body: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  if (group.failure case String failure)
                    GroupProblem(message: failure, onRetry: _refresh),
                  if (group.detail != null) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Người đi cùng',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        Text(
                          '${group.members.length} người',
                          style: TextStyle(color: context.mvp3.muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Người đi thực tế được tính theo thông tin chuyến đi, kể cả người chưa dùng ứng dụng.',
                      style: TextStyle(
                        color: context.mvp3.muted,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Column(
                      children: [
                        for (final (i, person) in group.members.indexed)
                          Padding(
                            key: ValueKey('group-member-${person['id']}'),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Row(
                              children: [
                                AvatarInitials(
                                  label: textField(person, 'display_name'),
                                  size: 42,
                                  background: context.mvp3
                                      .toneAt(i % 4)
                                      .background,
                                  foreground: context.mvp3
                                      .toneAt(i % 4)
                                      .foreground,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        textField(person, 'display_name'),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(fontSize: 15),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${groupRole(person)}${person['id'] == group.memberId ? ' · Bạn' : ''}',
                                        style: TextStyle(
                                          color: context.mvp3.muted,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isLeader &&
                                    group.canEdit &&
                                    person['id'] != group.memberId)
                                  PopupMenuButton<String>(
                                    tooltip:
                                        'Quản lý ${textField(person, 'display_name')}',
                                    onSelected: (_) => _remove(person),
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'remove',
                                        child: Text('Ngừng quyền tham gia'),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    if (isLeader) ...[
                      const SizedBox(height: 22),
                      const SectionHeader(title: 'Mã mời đang mở'),
                      const SizedBox(height: 10),
                      if (_inviteFailure case String failure)
                        GroupProblem(message: failure, onRetry: _refresh)
                      else if (active.isEmpty)
                        SurfaceCard(
                          color: context.mvp3.ground,
                          padding: const EdgeInsets.all(14),
                          child: const Text('Chưa có mã đang chờ sử dụng.'),
                        )
                      else
                        GroupedSettingsCard(
                          children: [
                            for (final invite in active)
                              GroupedActionRow(
                                icon: Icons.key_rounded,
                                iconBackground: context.mvp3.soft,
                                iconColor: context.mvp3.accent,
                                title:
                                    'Hết hạn ${groupDate(textField(invite, 'expires_at'))}',
                                subtitle: 'Gửi mã mới nếu người nhận không còn giữ mã.',
                                showChevron: false,
                                trailing: IconButton(
                                  onPressed: _busy || !group.canEdit
                                      ? null
                                      : () => _revoke(invite),
                                  tooltip: 'Thu hồi mã mời',
                                  icon: const Icon(
                                    Icons.cancel_outlined,
                                    color: AppColors.error,
                                  ),
                                ),
                              ),
                          ],
                        ),
                    ] else if (me != null &&
                        group.detail?['sample'] != true) ...[
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const Key('leave-group-people'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: context.mvp3.error,
                            side: BorderSide(
                              color: context.mvp3.error.withValues(alpha: 0.35),
                            ),
                            backgroundColor: context.mvp3.paper,
                          ),
                          onPressed: _busy ? null : () => _remove(me),
                          icon: const Icon(Icons.exit_to_app_rounded, size: 19),
                          label: const Text('Rời nhóm'),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          bottomNavigationBar: !isLeader || !group.canEdit
              ? null
              : GroupActions(
                  children: [
                    FilledButton.icon(
                      key: const Key('create-group-invite'),
                      onPressed: _busy ? null : _invite,
                      icon: const Icon(Icons.person_add_alt_1_outlined),
                      label: const Text('Tạo mã mời'),
                    ),
                    OutlinedButton(
                      key: const Key('add-group-guest'),
                      onPressed: _busy ? null : _guest,
                      child: const Text('Thêm người chưa dùng ứng dụng'),
                    ),
                  ],
                ),
        );
      },
    ),
  );
}
