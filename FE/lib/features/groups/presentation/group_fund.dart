import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/observability/correlation_id.dart';
import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';
import '../data/group_repository.dart';
import 'group_shared.dart';

class GroupFundSummary extends StatelessWidget {
  const GroupFundSummary({super.key, required this.fund, required this.onView});

  final Json fund;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final contributed = integerField(fund, 'contributed_vnd');
    final spent = integerField(fund, 'spent_vnd');
    return Material(
      color: context.mvp3.soft,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Số dư quỹ chung',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.mvp3.accent,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: context.mvp3.paper,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.savings_rounded,
                    size: 18,
                    color: context.mvp3.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              moneyVnd(integerField(fund, 'balance_vnd')),
              key: const Key('group-fund-balance'),
              style: AppTheme.numeric(
                TextStyle(
                  color: context.mvp3.ink,
                  fontSize: 28,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (contributed > 0)
              Semantics(
                label: 'Đã chi từ quỹ',
                child: LinearProgressIndicator(
                  value: (spent / contributed).clamp(0.0, 1.0),
                  backgroundColor: context.mvp3.trackBackground,
                  color: context.mvp3.accent,
                  minHeight: 9,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _FundMetric(
                    'Đã góp',
                    integerField(fund, 'contributed_vnd'),
                  ),
                ),
                Container(
                  width: 1,
                  height: 34,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  color: context.mvp3.trackBackground,
                ),
                Expanded(
                  child: _FundMetric(
                    'Đã chi từ quỹ',
                    integerField(fund, 'spent_vnd'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              key: const Key('view-group-contributions'),
              style: TextButton.styleFrom(
                backgroundColor: context.mvp3.paper,
                foregroundColor: context.mvp3.accent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                shape: const StadiumBorder(),
              ),
              onPressed: onView,
              icon: const Icon(Icons.people_outline_rounded, size: 18),
              label: const Text('Xem đóng góp'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FundMetric extends StatelessWidget {
  const _FundMetric(this.label, this.amount);

  final String label;
  final int amount;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(
          color: context.mvp3.muted,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        moneyVnd(amount),
        style: AppTheme.numeric(
          TextStyle(
            color: context.mvp3.ink,
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

class GroupContributionsScreen extends StatelessWidget {
  const GroupContributionsScreen({
    super.key,
    required this.group,
    required this.busy,
    required this.onDetails,
    required this.onEdit,
    required this.onRemove,
  });

  final GroupState group;
  final ValueNotifier<bool> busy;
  final ValueChanged<Json> onDetails;
  final ValueChanged<Json> onEdit;
  final ValueChanged<Json> onRemove;

  @override
  Widget build(BuildContext context) => GroupPolling(
    onRefresh: group.refresh,
    hasFailure: () => group.failure != null,
    child: Scaffold(
      appBar: AppBar(title: const Text('Đóng góp quỹ chung')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([group, busy]),
          builder: (context, _) {
            if (group.detail == null && group.failure == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final fund = jsonObject(group.detail?['fund']);
            final contributions = jsonObjects(fund['contributions']);
            final amounts = <String, int>{};
            for (final entry in contributions) {
              amounts.update(
                textField(entry, 'payer_id'),
                (amount) => amount + integerField(entry, 'amount_vnd'),
                ifAbsent: () => integerField(entry, 'amount_vnd'),
              );
            }
            return RefreshIndicator(
              onRefresh: group.refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (group.failure case final failure?)
                            GroupProblem(
                              message: failure,
                              onRetry: group.refresh,
                            ),
                          if (group.detail != null) ...[
                            Text(
                              'Đã góp theo từng người',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            for (final person in group.allMembers)
                              if (person['active'] != false ||
                                  amounts.containsKey(person['id']))
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.person_outline),
                                  title: Text(
                                    textField(person, 'display_name'),
                                  ),
                                  subtitle: Text(
                                    moneyVnd(amounts[person['id']] ?? 0),
                                  ),
                                ),
                            const SizedBox(height: 12),
                            Text(
                              'Các lần đóng quỹ',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            if (contributions.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(top: 8),
                                child: Text('Chưa có ai đóng quỹ.'),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    sliver: SliverList.builder(
                      itemCount: contributions.length,
                      itemBuilder: (context, index) {
                        final entry = contributions[index];
                        final demo = entry['method'] == 'demo';
                        final note = textField(entry, 'note');
                        return ListTile(
                          key: ValueKey('group-contribution-${entry['id']}'),
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.add_card_outlined),
                          title: Text(
                            '${group.name(textField(entry, 'payer_id'))} · '
                            '${moneyVnd(integerField(entry, 'amount_vnd'))}',
                          ),
                          subtitle: Text(
                            [
                              groupDate(textField(entry, 'created_at')),
                              if (demo) 'Mô phỏng',
                              if (note.isNotEmpty) note,
                            ].where((item) => item.isNotEmpty).join(' · '),
                          ),
                          onTap: () => onDetails(entry),
                          trailing: group.canEditExpense(entry)
                              ? PopupMenuButton<String>(
                                  tooltip: 'Tùy chọn khoản đóng quỹ',
                                  enabled: !busy.value,
                                  onSelected: (action) {
                                    if (action == 'edit') {
                                      onEdit(entry);
                                    } else {
                                      onRemove(entry);
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem<String>(
                                      value: 'edit',
                                      child: Text('Sửa khoản đóng quỹ'),
                                    ),
                                    PopupMenuItem<String>(
                                      value: 'remove',
                                      child: Text('Hủy ghi nhận'),
                                    ),
                                  ],
                                )
                              : const Icon(Icons.chevron_right),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}

class GroupContributionEditor extends StatefulWidget {
  const GroupContributionEditor({
    super.key,
    required this.group,
    this.existing,
  });

  final GroupState group;
  final Json? existing;

  @override
  State<GroupContributionEditor> createState() =>
      _GroupContributionEditorState();
}

class _GroupContributionEditorState extends State<GroupContributionEditor> {
  GroupState get group => widget.group;
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: widget.existing?['amount_vnd']?.toString() ?? '',
  );
  late final _note = TextEditingController(
    text: textField(widget.existing ?? {}, 'note'),
  );
  late String _contributor = group.memberId;
  late String _requestId = CorrelationId.create();
  late int? _version = widget.existing?['version'] as int?;
  Json? _lastSubmission;
  String? _failure;
  bool _demo = false;
  bool _busy = false;

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    final amount = int.parse(_amount.text);
    final existing = widget.existing;
    final submission = <String, dynamic>{
      'amount_vnd': amount,
      'note': _note.text.trim(),
      if (existing == null) ...{
        'member_id': _contributor,
        'method': _demo ? 'demo' : 'manual',
      },
      'version': ?_version,
    };
    final last = _lastSubmission;
    if (last != null &&
        submission.entries.any((entry) => last[entry.key] != entry.value)) {
      _requestId = CorrelationId.create();
    }
    _lastSubmission = submission;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      if (_demo) {
        final approved = await confirmGroupAction(
          context,
          title: 'Xác nhận đóng quỹ thử?',
          description:
              'Ghi ${moneyVnd(amount)} vào quỹ dùng thử. Không phát sinh giao dịch tiền thật.',
          action: 'Xác nhận',
        );
        if (!approved || !mounted) return;
      }
      final response = existing == null
          ? await group.repository.createFundContribution(
              group.tripId,
              submission,
              _requestId,
            )
          : await group.repository.updateFundContribution(
              group.tripId,
              textField(existing, 'id'),
              submission,
            );
      if (mounted) Navigator.pop(context, response);
    } catch (error) {
      if (error is ApiException && error.statusCode == 409) {
        await group.refresh();
        if (existing != null) {
          final id = textField(existing, 'id');
          final contributions = jsonObjects(
            jsonObject(group.detail?['fund'])['contributions'],
          );
          for (final item in contributions) {
            if (textField(item, 'id') == id) {
              _version = item['version'] as int?;
              break;
            }
          }
        }
      }
      if (mounted) {
        setState(() => _failure = groupError(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    final canDemo =
        !editing &&
        _contributor == group.memberId &&
        jsonObject(group.detail?['fund'])['demo_payment_available'] == true;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Sửa khoản đóng quỹ' : 'Đóng quỹ')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (editing) ...[
                Text(
                  'Người đóng · ${group.name(textField(widget.existing!, 'payer_id'))}',
                ),
                const SizedBox(height: 16),
              ] else if (group.isLeader) ...[
                DropdownButtonFormField<String>(
                  style: Theme.of(context).textTheme.bodyLarge,
                  initialValue: _contributor,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Người đóng'),
                  items: [
                    for (final person in group.members)
                      DropdownMenuItem(
                        value: textField(person, 'id'),
                        child: Text(
                          person['id'] == group.memberId
                              ? 'Bạn'
                              : textField(person, 'display_name'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                          _contributor = value ?? group.memberId;
                          if (_contributor != group.memberId) _demo = false;
                        }),
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                key: const Key('group-contribution-amount'),
                controller: _amount,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 13,
                decoration: const InputDecoration(
                  labelText: 'Số tiền đóng',
                  suffixText: '₫',
                ),
                validator: (value) {
                  final amount = int.tryParse(value ?? '') ?? 0;
                  if (amount <= 0) return 'Nhập số tiền lớn hơn 0.';
                  if (amount > 1_000_000_000_000) {
                    return 'Số tiền tối đa là ${moneyVnd(1_000_000_000_000)}.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('group-contribution-note'),
                controller: _note,
                enabled: !_busy,
                maxLength: 500,
                maxLines: 3,
                minLines: 1,
                decoration: const InputDecoration(
                  labelText: 'Ghi chú (tùy chọn)',
                  hintText: 'Ví dụ: Đóng quỹ đợt đầu',
                ),
              ),
              if (canDemo)
                SwitchListTile(
                  key: const Key('group-contribution-demo'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Thanh toán thử'),
                  subtitle: const Text('Chỉ dùng trong chế độ dùng thử.'),
                  value: _demo,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _demo = value),
                ),
              const SizedBox(height: 8),
              if (_failure case final failure?)
                GroupProblem(message: failure, onRetry: _submit)
              else if (!_demo && !editing)
                Text(
                  group.detail?['sample'] == true
                      ? 'Chỉ cập nhật quỹ mẫu. Không có giao dịch tiền thật.'
                      : 'Ghi nhận số tiền đã đóng trực tiếp cho nhóm.',
                ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('save-group-contribution'),
                onPressed: _busy ? null : _submit,
                child: Text(
                  _busy
                      ? 'Đang ghi…'
                      : editing
                      ? 'Lưu thay đổi'
                      : _demo
                      ? 'Xác nhận đóng thử'
                      : 'Ghi đã đóng quỹ',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
