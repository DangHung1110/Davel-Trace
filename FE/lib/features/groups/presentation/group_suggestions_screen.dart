import 'package:flutter/material.dart';

import '../../../shared/widgets/app_alerts.dart';
import '../../../shared/widgets/mvp3_components.dart';

import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';
import '../data/group_repository.dart';
import 'group_shared.dart';
import 'group_suggestion_import.dart';

const _kinds = {
  'place': 'Điểm muốn ghé',
  'interest': 'Sở thích',
  'food': 'Ăn uống',
  'avoid': 'Điểm nên tránh',
  'accessibility': 'Hỗ trợ di chuyển',
  'profile': 'Sở thích từ hồ sơ',
};

class GroupSuggestionsScreen extends StatefulWidget {
  const GroupSuggestionsScreen({super.key, required this.group});
  final GroupState group;

  @override
  State<GroupSuggestionsScreen> createState() => _GroupSuggestionsScreenState();
}

class _GroupSuggestionsScreenState extends State<GroupSuggestionsScreen> {
  GroupState get group => widget.group;
  bool _busy = false;

  Future<void> _run(
    Future<Json> Function() request, {
    String? successMessage,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      group.update(await request());
      if (mounted && successMessage != null) {
        showAppSuccess(context, successMessage);
      }
    } catch (error) {
      if (mounted) showAppError(context, groupError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final result = await Navigator.of(context).push<Json>(
      MaterialPageRoute(builder: (_) => _SuggestionEditor(group: group)),
    );
    if (result != null && mounted) {
      group.update(result);
      showAppSuccess(context, 'Đã gửi góp ý cho nhóm.');
    }
  }

  Future<void> _addByText() async {
    final result = await Navigator.of(context).push<Json>(
      MaterialPageRoute(builder: (_) => GroupSuggestionImport(group: group)),
    );
    if (result != null && mounted) {
      group.update(result);
      showAppSuccess(context, 'Đã thêm các góp ý cho nhóm.');
    }
  }

  Future<void> _import() async {
    final confirmed = await confirmGroupAction(
      context,
      title: 'Dùng sở thích từ hồ sơ?',
      description: 'Sở thích phù hợp sẽ được thêm vào góp ý cho chuyến này và hiện với người trong nhóm.',
      action: 'Dùng sở thích',
    );
    if (!confirmed || !mounted) return;
    await _run(
      () => group.repository.post(group.tripId, '/suggestions', {
        'kind': 'interest',
        'title': 'Sở thích từ hồ sơ',
        'use_profile': true,
      }),
      successMessage: 'Đã thêm sở thích từ hồ sơ vào góp ý nhóm.',
    );
  }

  Future<void> _remove(Json item) async {
    final confirmed = await confirmGroupAction(
      context,
      title: 'Xóa góp ý?',
      description:
          'Góp ý này sẽ không được tính khi nhóm trưởng lập lịch lần tới.',
      action: 'Xóa góp ý',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await _run(
      () => group.repository.delete(group.tripId, '/suggestions/${item['id']}'),
      successMessage: 'Đã xóa góp ý.',
    );
  }

  @override
  Widget build(BuildContext context) => GroupPolling(
    onRefresh: group.refresh,
    hasFailure: () => group.failure != null,
    child: ListenableBuilder(
      listenable: group,
      builder: (context, _) {
        final suggestions = jsonObjects(group.detail?['suggestions']);
        return Scaffold(
          backgroundColor: context.mvp3.paper,
          appBar: AppBar(
            title: const Text('Góp ý chuyến đi'),
            actions: [
              if (group.canEdit)
                IconButton(
                  tooltip: 'Dùng sở thích từ hồ sơ',
                  onPressed: _busy ? null : _import,
                  icon: const Icon(Icons.manage_accounts_outlined),
                ),
            ],
          ),
          body: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: group.refresh,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                itemCount: suggestions.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (group.failure case final failure?)
                            GroupProblem(
                              message: failure,
                              onRetry: group.refresh,
                            ),
                          Text(
                            'Bạn muốn ghé đâu?',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Chọn một điểm bạn muốn ghé nhất. Cả nhóm có thể ủng hộ đề xuất trước khi nhóm trưởng tạo lịch.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          if (group.canEdit) ...[
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              key: const Key('open-group-text-idea'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                side: const BorderSide(
                                  color: Color(0xFFBAE6FD),
                                ),
                                backgroundColor: AppColors.sand,
                              ),
                              onPressed: _busy ? null : _addByText,
                              icon: const Icon(
                                Icons.auto_awesome_outlined,
                                size: 18,
                              ),
                              label: Text(
                                group.detail?['sample'] == true
                                    ? 'Nhập nhiều góp ý'
                                    : 'Nhập góp ý với AI',
                              ),
                            ),
                          ],
                          if (suggestions.isEmpty && group.detail != null) ...[
                            const SizedBox(height: 16),
                            SurfaceCard(
                              color: context.mvp3.ground,
                              padding: const EdgeInsets.all(18),
                              child: const GroupStatus(
                                icon: Icons.place_outlined,
                                text: 'Chưa có góp ý. Bạn có thể gửi ý kiến đầu tiên.',
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }
                  final item = suggestions[index - 1];
                  final member = textField(item, 'member_id');
                  final authorName = group.name(member);
                  final type = textField(item, 'kind');
                  final id = textField(item, 'id');
                  final enabled = item['approved'] == true;
                  final voted = item['voted'] == true;
                  final mayRemove =
                      group.canEdit &&
                      ((member == group.memberId &&
                              (!enabled || group.isLeader)) ||
                          (group.isLeader &&
                              group.members.any(
                                (person) =>
                                    person['id'] == member &&
                                    person['is_guest'] == true,
                              )));
                  final mayApprove =
                      group.canEdit &&
                      group.isLeader &&
                      const {'place', 'avoid', 'accessibility'}.contains(type);
                  return Padding(
                    key: ValueKey('group-suggestion-$id'),
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: context.mvp3.line),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              IconBadge(
                                icon: switch (type) {
                                  'place' => Icons.place_outlined,
                                  'avoid' => Icons.block_rounded,
                                  'accessibility' => Icons.accessible_rounded,
                                  _ => Icons.chat_bubble_outline,
                                },
                                background: context.mvp3.soft,
                                foreground: context.mvp3.accent,
                                size: 40,
                                iconSize: 20,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      textField(item, 'title'),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${_kinds[type] ?? 'Góp ý'} · $authorName',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (mayRemove || mayApprove)
                                PopupMenuButton<String>(
                                  tooltip: 'Tùy chọn góp ý',
                                  enabled: !_busy,
                                  onSelected: (action) async {
                                    if (action == 'remove') {
                                      await _remove(item);
                                    } else {
                                      await _run(
                                        () => group.repository.put(
                                          group.tripId,
                                          '/suggestions/$id/approval',
                                          {'enabled': !enabled},
                                        ),
                                      );
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    if (mayApprove)
                                      PopupMenuItem(
                                        value: 'approve',
                                        child: Text(
                                          enabled
                                              ? 'Bỏ khỏi điều kiện chung'
                                              : 'Đưa vào điều kiện chung',
                                        ),
                                      ),
                                    if (mayRemove)
                                      const PopupMenuItem(
                                        value: 'remove',
                                        child: Text('Xóa góp ý'),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                          if (textField(item, 'notes').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(0, 10, 8, 0),
                              child: Text(
                                textField(item, 'notes'),
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: context.mvp3.ink),
                              ),
                            ),
                          if (type == 'place' &&
                              integerField(item, 'support_count') > 1)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                '${integerField(item, 'support_count')} người quan tâm đến điểm này',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: context.mvp3.muted),
                              ),
                            ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (enabled)
                                StatusPill(
                                  icon: Icons.verified_rounded,
                                  label: type == 'place'
                                      ? 'Điểm bắt buộc'
                                      : 'Điều kiện chung',
                                  background: AppColors.successSoft,
                                  foreground: AppColors.success,
                                ),
                              if (item['priority'] == true)
                                StatusPill(
                                  icon: Icons.star_rounded,
                                  label: 'Ưu tiên của $authorName',
                                  background: AppColors.warningSoft,
                                  foreground: AppColors.warning,
                                ),
                              if (type == 'place')
                                Mvp3VoteOptionTile(
                                  key: ValueKey('vote-suggestion-$id'),
                                  label: voted ? 'Đã ủng hộ' : 'Ủng hộ',
                                  votes: integerField(item, 'votes'),
                                  fraction: group.members.isEmpty
                                      ? 0
                                      : integerField(item, 'votes') /
                                            group.members.length,
                                  selected: voted,
                                  onTap: _busy || !group.canEdit
                                      ? null
                                      : () => _run(
                                          () => group.repository.put(
                                            group.tripId,
                                            '/suggestions/$id/vote',
                                            {'enabled': !voted},
                                          ),
                                        ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          bottomNavigationBar: !group.canEdit
              ? null
              : GroupActions(
                  children: [
                    FilledButton.icon(
                      key: const Key('add-group-suggestion'),
                      onPressed: _busy ? null : _add,
                      icon: const Icon(Icons.add),
                      label: const Text('Gửi góp ý'),
                    ),
                  ],
                ),
        );
      },
    ),
  );
}

class _SuggestionEditor extends StatefulWidget {
  const _SuggestionEditor({required this.group});
  final GroupState group;

  @override
  State<_SuggestionEditor> createState() => _SuggestionEditorState();
}

class _SuggestionEditorState extends State<_SuggestionEditor> {
  GroupState get group => widget.group;
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _notes = TextEditingController();
  late String _member = group.memberId;
  String _kind = 'place';
  bool _priority = true;
  bool _busy = false;
  PoiItem? _place;
  String? _error;
  bool get _catalogOnly => _kind == 'place' || _kind == 'avoid';

  Future<void> _pick() async {
    final place = await Navigator.of(context).push<PoiItem>(
      MaterialPageRoute(
        builder: (_) => GroupPlacePicker(
          repository: group.repository,
          showAll: group.detail?['sample'] == true,
        ),
      ),
    );
    if (place != null && mounted) {
      setState(() {
        _place = place;
        _error = null;
      });
    }
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    if (_catalogOnly && _place == null) {
      setState(() => _error = 'Chọn địa điểm bạn muốn góp ý.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await group.repository.post(
        group.tripId,
        '/suggestions',
        {
          'kind': _kind,
          'title': _catalogOnly ? _place!.name : _title.text.trim(),
          if (_catalogOnly) 'poi_id': _place!.id,
          if (_member != group.memberId) 'member_id': _member,
          if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
          'priority': _kind == 'place' && _priority,
        },
      );
      if (mounted) Navigator.pop(context, response);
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
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final guests = group.members.where((person) => person['is_guest'] == true);
    return Scaffold(
      appBar: AppBar(title: const Text('Gửi góp ý')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (group.isLeader && guests.isNotEmpty) ...[
                  DropdownButtonFormField<String>(
                    style: Theme.of(context).textTheme.bodyLarge,
                    initialValue: _member,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Góp ý cho'),
                    items: [
                      DropdownMenuItem(
                        value: group.memberId,
                        child: const Text('Tôi'),
                      ),
                      for (final guest in guests)
                        DropdownMenuItem(
                          value: textField(guest, 'id'),
                          child: Text(
                            textField(guest, 'display_name'),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) {
                            if (value != null) setState(() => _member = value);
                          },
                  ),
                  const SizedBox(height: 16),
                ],
                DropdownButtonFormField<String>(
                  style: Theme.of(context).textTheme.bodyLarge,
                  initialValue: _kind,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Loại góp ý'),
                  items: [
                    for (final entry in _kinds.entries.where(
                      (entry) => entry.key != 'profile',
                    ))
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() {
                              _kind = value;
                              _error = null;
                            });
                          }
                        },
                ),
                const SizedBox(height: 16),
                if (_catalogOnly)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _pick,
                    icon: const Icon(Icons.place_outlined),
                    label: Text(_place?.name ?? 'Tìm địa điểm'),
                  )
                else
                  TextFormField(
                    controller: _title,
                    maxLength: 120,
                    decoration: const InputDecoration(
                      labelText: 'Bạn muốn nhóm lưu ý điều gì?',
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Nhập nội dung góp ý.'
                        : null,
                    enabled: !_busy,
                  ),
                if (_kind == 'place')
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Điểm muốn ghé nhất'),
                    subtitle: const Text(
                      'Chọn ưu tiên mới sẽ thay ưu tiên cũ.',
                    ),
                    value: _priority,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _priority = value),
                  ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notes,
                  maxLength: 400,
                  maxLines: 3,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: 'Ghi chú cho cả nhóm (tùy chọn)',
                  ),
                ),
                if (_error case final error?) ...[
                  const SizedBox(height: 8),
                  AppInlineAlert(
                    message: error,
                    onDismiss: () => setState(() => _error = null),
                  ),
                ],
                const SizedBox(height: 8),
                FilledButton(
                  key: const Key('submit-group-suggestion'),
                  onPressed: _busy ? null : _submit,
                  child: Text(_busy ? 'Đang gửi…' : 'Gửi góp ý'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
