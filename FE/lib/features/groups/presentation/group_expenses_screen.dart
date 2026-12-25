import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../shared/widgets/app_alerts.dart';
import '../../../shared/widgets/mvp3_components.dart';

import 'package:flutter/services.dart';

import '../../../core/observability/correlation_id.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';
import '../data/group_repository.dart';
import '../data/split_shares.dart';
import 'group_fund.dart';
import 'group_shared.dart';

class GroupExpensesScreen extends StatefulWidget {
  const GroupExpensesScreen({super.key, required this.group});
  final GroupState group;

  @override
  State<GroupExpensesScreen> createState() => _GroupExpensesScreenState();
}

class _GroupExpensesScreenState extends State<GroupExpensesScreen> {
  GroupState get group => widget.group;
  final _busy = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    if (group.detail == null) unawaited(group.refresh());
  }

  Future<void> _edit({Json? existing, bool repayment = false}) => _openEditor(
    _GroupExpenseEditor(group: group, existing: existing, repayment: repayment),
    successMessage: repayment
        ? 'Đã ghi nhận khoản hoàn tiền.'
        : existing == null
        ? 'Đã lưu khoản chi mới.'
        : 'Đã cập nhật khoản chi.',
  );

  Future<void> _delete(Json item) async {
    if (_busy.value) return;
    final contribution = item['kind'] == 'contribution';
    final fundExpense = item['source'] == 'fund';
    _busy.value = true;
    try {
      final agreed = await confirmGroupAction(
        context,
        title: contribution
            ? 'Hủy ghi nhận đóng quỹ?'
            : item['kind'] == 'settlement'
            ? 'Bỏ ghi nhận hoàn tiền?'
            : 'Xóa khoản chi?',
        description: contribution || fundExpense
            ? 'Số dư quỹ và lịch sử giao dịch sẽ được cập nhật.'
            : 'Số tiền cần hoàn giữa các thành viên sẽ được tính lại.',
        action: 'Xác nhận xóa',
        destructive: true,
      );
      if (!agreed || !mounted) return;
      group.update(
        await group.repository.delete(group.tripId, '/expenses/${item['id']}'),
      );
      if (mounted) {
        showAppSuccess(
          context,
          contribution
              ? 'Đã hủy khoản đóng quỹ.'
              : item['kind'] == 'settlement'
              ? 'Đã xóa khoản hoàn tiền.'
              : 'Đã xóa khoản chi.',
        );
      }
    } catch (error) {
      if (mounted) showAppError(context, groupError(error));
    } finally {
      if (mounted) _busy.value = false;
    }
  }

  void _history(Json item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _GroupExpenseDetails(group: group, item: item),
      ),
    );
  }

  Future<void> _contribute([Json? existing]) => _openEditor(
    GroupContributionEditor(group: group, existing: existing),
    successMessage: existing == null
        ? 'Đã ghi nhận khoản đóng quỹ.'
        : 'Đã cập nhật khoản đóng quỹ.',
  );

  Future<void> _openEditor(Widget editor, {String? successMessage}) async {
    if (_busy.value) return;
    _busy.value = true;
    try {
      final response = await Navigator.of(context)
          .push<Json>(MaterialPageRoute(builder: (_) => editor));
      if (response != null && mounted) {
        group.update(response);
        if (successMessage != null) showAppSuccess(context, successMessage);
      }
    } finally {
      if (mounted) _busy.value = false;
    }
  }

  void _viewContributions() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GroupContributionsScreen(
          group: group,
          busy: _busy,
          onDetails: _history,
          onEdit: _contribute,
          onRemove: _delete,
        ),
      ),
    );
  }

  Widget _expenseTile(Json item) {
    final id = textField(item, 'id');
    final repayment = item['kind'] == 'settlement';
    final fromFund = item['source'] == 'fund' && !repayment;
    final payer = group.name(textField(item, 'payer_id'));
    final attendees = item['member_ids'] as List? ?? const [];
    final note = textField(item, 'note');
    final canChange = group.canEditExpense(item);
    final description = repayment && attendees.isNotEmpty
        ? '$payer hoàn cho ${group.name(attendees.first.toString())}'
        : fromFund
        ? '${attendees.length} người cùng dùng'
        : '$payer ứng trước · ${attendees.length} người chia';
    return Padding(
      key: ValueKey('group-expense-$id'),
      padding: const EdgeInsets.only(bottom: 10),
      child: SurfaceCard(
        elevated: true,
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: () => _history(item),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                IconBadge(
                  icon: repayment
                      ? Icons.currency_exchange_rounded
                      : fromFund
                      ? Icons.savings_rounded
                      : Icons.receipt_long_rounded,
                  background: repayment
                      ? AppColors.successSoft
                      : fromFund
                      ? AppColors.sand
                      : AppColors.secondarySoft,
                  foreground: repayment
                      ? AppColors.success
                      : fromFund
                      ? AppColors.primary
                      : AppColors.secondary,
                  size: 40,
                  iconSize: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        textField(item, 'label'),
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontSize: 14.5),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$description${note.isEmpty ? '' : '\n$note'}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    moneyVnd(integerField(item, 'amount_vnd')),
                    textAlign: TextAlign.end,
                    style: AppTheme.numeric(
                      Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                if (canChange)
                  PopupMenuButton<String>(
                    tooltip: 'Tùy chọn khoản chi',
                    enabled: !_busy.value,
                    onSelected: (action) async {
                      if (action == 'edit') {
                        await _edit(existing: item);
                      } else {
                        await _delete(item);
                      }
                    },
                    itemBuilder: (_) => [
                      if (!repayment)
                        const PopupMenuItem(
                          value: 'edit',
                          child: Text('Sửa khoản chi'),
                        ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Xóa khoản đã ghi'),
                      ),
                    ],
                  )
                else
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.subtle,
                      size: 20,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _busy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GroupPolling(
    onRefresh: group.refresh,
    hasFailure: () => group.failure != null,
    child: ListenableBuilder(
      listenable: Listenable.merge([group, _busy]),
      builder: (context, _) {
        final detail = group.detail ?? {};
        final entries = jsonObjects(detail['expenses']);
        final fund = jsonObject(detail['fund']);
        final fundExpenses = entries
            .where((entry) => entry['source'] == 'fund')
            .toList();
        final personalEntries = entries
            .where((entry) => entry['source'] != 'fund')
            .toList();
        final balance = jsonObject(detail['balance']);
        final spent = integerField(detail, 'spent_vnd');
        final budget = integerField(detail, 'budget_vnd');
        return Scaffold(
          appBar: AppBar(title: const Text('Chi tiêu chung')),
          body: SafeArea(
            bottom: false,
            child: group.detail == null && group.failure == null
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: group.refresh,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                          sliver: SliverToBoxAdapter(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (group.failure case String failure)
                                  GroupProblem(
                                    message: failure,
                                    onRetry: group.refresh,
                                  ),
                                if (group.detail != null) ...[
                                  GroupFundSummary(
                                    fund: fund,
                                    onView: _viewContributions,
                                  ),
                                  const SizedBox(height: 12),
                                  SurfaceCard(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                'Cả nhóm đã chi ${moneyVnd(spent)}',
                                                style: AppTheme.numeric(
                                                  Theme.of(context)
                                                      .textTheme
                                                      .titleSmall,
                                                ),
                                              ),
                                            ),
                                            if (budget > 0) ...[
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  'Ngân sách ${moneyVnd(budget)}',
                                                  textAlign: TextAlign.end,
                                                  style: AppTheme.numeric(
                                                    Theme.of(context)
                                                        .textTheme
                                                        .bodySmall,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        if (budget > 0) ...[
                                          const SizedBox(height: 8),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                            child: LinearProgressIndicator(
                                              value: (spent / budget).clamp(
                                                0.0,
                                                1.0,
                                              ),
                                              minHeight: 6,
                                              backgroundColor:
                                                  context.mvp3.line,
                                              color: spent > budget
                                                  ? context.mvp3.error
                                                  : context.mvp3.accent,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  const SectionHeader(
                                    title: 'Khoản chi từ quỹ',
                                  ),
                                  const SizedBox(height: 10),
                                  if (fundExpenses.isEmpty)
                                    SurfaceCard(
                                      color: context.mvp3.ground,
                                      padding: const EdgeInsets.all(14),
                                      child: const Text(
                                        'Chưa có khoản chi từ quỹ.',
                                      ),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverList.builder(
                            itemCount: fundExpenses.length,
                            itemBuilder: (_, index) =>
                                _expenseTile(fundExpenses[index]),
                          ),
                        ),
                        if (group.detail != null)
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
                            sliver: SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SectionHeader(
                                    title: 'Ứng trước và hoàn tiền',
                                    trailing:
                                        group.canEdit &&
                                            (group.isLeader ||
                                                integerField(
                                                      balance,
                                                      group.memberId,
                                                    ) !=
                                                    0) &&
                                            balance.values.any(
                                              (value) =>
                                                  value is num && value < 0,
                                            ) &&
                                            balance.values.any(
                                              (value) =>
                                                  value is num && value > 0,
                                            )
                                        ? OutlinedButton.icon(
                                            key: const Key(
                                              'record-group-settlement',
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              minimumSize: const Size(44, 36),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 6,
                                                  ),
                                              shape: const StadiumBorder(),
                                            ),
                                            onPressed: _busy.value
                                                ? null
                                                : () => _edit(repayment: true),
                                            icon: const Icon(
                                              Icons.currency_exchange_rounded,
                                              size: 16,
                                              color: AppColors.primary,
                                            ),
                                            label: const Text(
                                              'Ghi đã hoàn tiền',
                                              style: TextStyle(fontSize: 12.5),
                                            ),
                                          )
                                        : null,
                                  ),
                                  const SizedBox(height: 10),
                                  if (balance.values.every(
                                    (value) => value == 0,
                                  ))
                                    SurfaceCard(
                                      color: context.mvp3.ground,
                                      padding: const EdgeInsets.all(14),
                                      child: const Text(
                                        'Không còn khoản ứng trước phải hoàn.',
                                      ),
                                    )
                                  else
                                    GroupedSettingsCard(
                                      children: [
                                        for (final person
                                            in group.allMembers.where(
                                              (person) =>
                                                  integerField(
                                                    balance,
                                                    textField(person, 'id'),
                                                  ) !=
                                                  0,
                                            ))
                                          _BalanceRow(
                                            group: group,
                                            person: person,
                                            amount: integerField(
                                              balance,
                                              textField(person, 'id'),
                                            ),
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ),
                        for (final settled in [false, true])
                          if (personalEntries.any(
                            (entry) =>
                                (entry['kind'] == 'settlement') == settled,
                          )) ...[
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  18,
                                  16,
                                  8,
                                ),
                                child: SectionHeader(
                                  title: settled
                                      ? 'Đã hoàn trả'
                                      : 'Khoản chi cá nhân',
                                ),
                              ),
                            ),
                            SliverPadding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              sliver: SliverList.list(
                                children: [
                                  for (final entry in personalEntries)
                                    if ((entry['kind'] == 'settlement') ==
                                        settled)
                                      _expenseTile(entry),
                                ],
                              ),
                            ),
                          ],
                        const SliverToBoxAdapter(child: SizedBox(height: 30)),
                      ],
                    ),
                  ),
          ),
          bottomNavigationBar: !group.canEdit
              ? null
              : GroupActions(
                  children: [
                    FilledButton.icon(
                      key: const Key('add-group-expense'),
                      onPressed: _busy.value ? null : () => _edit(),
                      icon: const Icon(Icons.add),
                      label: const Text('Ghi khoản chi'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('add-group-contribution'),
                      onPressed: _busy.value ? null : _contribute,
                      icon: const Icon(Icons.savings_outlined),
                      label: const Text('Đóng quỹ'),
                    ),
                  ],
                ),
        );
      },
    ),
  );
}

class _BalanceRow extends StatelessWidget {
  const _BalanceRow({
    required this.group,
    required this.person,
    required this.amount,
  });
  final GroupState group;
  final Json person;
  final int amount;

  @override
  Widget build(BuildContext context) {
    final mine = person['id'] == group.memberId;
    final name = mine ? 'Bạn' : textField(person, 'display_name');
    final positive = amount > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Mvp3ListRow(
        icon: positive ? Icons.south_west_rounded : Icons.north_east_rounded,
        title: name,
        subtitle: positive
            ? 'Sẽ nhận lại ${moneyVnd(amount)}'
            : 'Cần hoàn ${moneyVnd(amount.abs())}',
        toneIndex: positive ? 0 : 2,
        trailing: const SizedBox.shrink(),
      ),
    );
  }
}

class _GroupExpenseEditor extends StatefulWidget {
  const _GroupExpenseEditor({
    required this.group,
    this.existing,
    required this.repayment,
  });
  final GroupState group;
  final Json? existing;
  final bool repayment;

  @override
  State<_GroupExpenseEditor> createState() => _GroupExpenseEditorState();
}

class _GroupExpenseEditorState extends State<_GroupExpenseEditor> {
  GroupState get group => widget.group;
  final _form = GlobalKey<FormState>();
  String _requestId = CorrelationId.create();
  String? _lastSubmission;
  late final _label = TextEditingController(
    text: widget.repayment
        ? 'Hoàn tiền'
        : textField(widget.existing ?? {}, 'label'),
  );
  late final _amount = TextEditingController(
    text: widget.existing?['amount_vnd']?.toString() ?? '',
  );
  late final _note = TextEditingController(
    text: textField(widget.existing ?? {}, 'note'),
  );
  late final _balance = jsonObject(group.detail?['balance']);
  late final _fund = jsonObject(group.detail?['fund']);
  late bool _fromFund =
      !widget.repayment &&
      (widget.existing?['source'] == 'fund' ||
          (widget.existing == null &&
              group.isLeader &&
              integerField(_fund, 'balance_vnd') > 0));
  late final _included = <String>{
    if (!widget.repayment)
      ...((widget.existing?['member_ids'] as List?)?.map(
            (id) => id.toString(),
          ) ??
          group.members.map((person) => textField(person, 'id'))),
  };
  late String? _payer = widget.repayment
      ? (_debtors.firstOrNull?['id'] as String?)
      : (widget.existing?['payer_id'] as String?) ?? group.memberId;
  String? _recipient;
  String? _failure;
  bool _busy = false;

  int get _availableFund =>
      integerField(_fund, 'balance_vnd') +
      (widget.existing?['source'] == 'fund'
          ? integerField(widget.existing!, 'amount_vnd')
          : 0);

  List<Json> get _debtors => _eligible
      .where(
        (person) =>
            integerField(_balance, textField(person, 'id')) < 0 &&
            (group.isLeader ||
                person['id'] == group.memberId ||
                integerField(_balance, group.memberId) > 0),
      )
      .toList();

  List<Json> get _eligible => widget.repayment
      ? group.allMembers
            .where(
              (person) => integerField(_balance, textField(person, 'id')) != 0,
            )
            .toList()
      : group.allMembers
            .where(
              (person) =>
                  person['active'] != false ||
                  _included.contains(person['id']) ||
                  person['id'] == widget.existing?['payer_id'],
            )
            .toList();

  int? get _maxSettleable {
    if (!widget.repayment || _payer == null || _recipient == null) return null;
    final owes = -integerField(_balance, _payer!);
    final owed = integerField(_balance, _recipient!);
    if (owes <= 0 || owed <= 0) return null;
    return math.min(owes, owed);
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    final payer = _payer;
    if ((!_fromFund && (payer == null || payer.isEmpty)) ||
        (!widget.repayment && _included.isEmpty) ||
        (widget.repayment && (_recipient == null || payer == _recipient))) {
      setState(
        () => _failure = widget.repayment
            ? 'Chọn người hoàn và người nhận.'
            : 'Chọn ít nhất một người cùng chia.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _failure = null;
    });
    final amount = int.parse(_amount.text);
    final body = {
      'kind': widget.repayment ? 'settlement' : 'expense',
      'label': _label.text.trim(),
      'payer_id': _fromFund ? group.memberId : payer!,
      'member_ids': widget.repayment
          ? [_recipient!]
          : (_included.toList()..sort()),
      'amount_vnd': amount,
      if (_fromFund) 'source': 'fund',
      if (!widget.repayment) 'note': _note.text.trim(),
      if (widget.existing?['version'] != null)
        'version': widget.existing!['version'],
    };
    try {
      if (widget.repayment) {
        final accepted = await confirmGroupAction(
          context,
          title: 'Ghi nhận đã hoàn tiền?',
          description:
              '${group.name(payer!)} đã gửi ${moneyVnd(amount)} cho ${group.name(_recipient!)}.',
          action: 'Ghi đã hoàn',
        );
        if (!accepted || !mounted) return;
      }
      final id = widget.existing?['id'];
      final submission = jsonEncode(body);
      if (_lastSubmission != null && submission != _lastSubmission) {
        _requestId = CorrelationId.create();
      }
      _lastSubmission = submission;
      final detail = id == null
          ? await group.repository.createExpense(group.tripId, body, _requestId)
          : await group.repository.patch(group.tripId, '/expenses/$id', body);
      if (mounted) Navigator.pop(context, detail);
    } catch (error) {
      if (mounted) {
        setState(() => _failure = groupError(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shares = splitShares(int.tryParse(_amount.text) ?? 0, _included);
    final payers = widget.repayment ? _debtors : _eligible;
    final recipients = _eligible
        .where(
          (member) =>
              member['id'] != _payer &&
              integerField(_balance, textField(member, 'id')) > 0 &&
              (group.isLeader ||
                  _payer == group.memberId ||
                  member['id'] == group.memberId),
        )
        .toList();
    final title = widget.repayment
        ? 'Ghi đã hoàn tiền'
        : widget.existing == null
        ? 'Ghi khoản chi'
        : 'Sửa khoản chi';
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.repayment) ...[
                  const Text(
                    'Chỉ ghi khoản tiền đã chuyển giữa các thành viên.',
                  ),
                  const SizedBox(height: 16),
                ] else ...[
                  if (widget.existing == null &&
                      (group.isLeader || group.detail?['sample'] == true)) ...[
                    DropdownButtonFormField<String>(
                      style: Theme.of(context).textTheme.bodyLarge,
                      key: const Key('group-expense-source'),
                      initialValue: _fromFund ? 'fund' : 'personal',
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Nguồn tiền',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'fund',
                          child: Text('Quỹ chung'),
                        ),
                        DropdownMenuItem(
                          value: 'personal',
                          child: Text('Thành viên ứng trước'),
                        ),
                      ],
                      onChanged: _busy
                          ? null
                          : (value) =>
                                setState(() => _fromFund = value == 'fund'),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    key: const Key('group-expense-name'),
                    controller: _label,
                    maxLength: 120,
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      labelText: 'Tên khoản chi',
                      hintText: 'Ví dụ: Taxi đến khách sạn',
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Nhập tên khoản chi.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  key: const Key('group-expense-amount'),
                  onChanged: (_) => setState(() {}),
                  controller: _amount,
                  maxLength: 13,
                  enabled: !_busy,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: 'Số tiền',
                    suffixText: '₫',
                    helperText: _maxSettleable != null
                        ? 'Tối đa có thể hoàn: ${moneyVnd(_maxSettleable!)}'
                        : null,
                  ),
                  validator: (value) {
                    final amount = int.tryParse(value ?? '') ?? 0;
                    if (amount <= 0) return 'Nhập số tiền lớn hơn 0.';
                    if (amount > 1_000_000_000_000) {
                      return 'Số tiền tối đa là ${moneyVnd(1_000_000_000_000)}.';
                    }
                    if (_fromFund && amount > _availableFund) {
                      return 'Số dư khả dụng là ${moneyVnd(_availableFund)}.';
                    }
                    final maxSettle = _maxSettleable;
                    if (widget.repayment &&
                        maxSettle != null &&
                        amount > maxSettle) {
                      return 'Số tiền hoàn tối đa giữa hai người này là ${moneyVnd(maxSettle)}.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                if (_fromFund)
                  Text(
                    'Quỹ có thể dùng ${moneyVnd(_availableFund)}. '
                    'Số dư quỹ sẽ giảm khi lưu khoản chi.',
                  )
                else
                  DropdownButtonFormField<String>(
                    style: Theme.of(context).textTheme.bodyLarge,
                    key: const Key('group-expense-payer'),
                    initialValue: payers.any((person) => person['id'] == _payer)
                        ? _payer
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: widget.repayment
                          ? 'Người đã hoàn'
                          : 'Người đã trả',
                    ),
                    items: [
                      for (final person in payers)
                        DropdownMenuItem(
                          value: textField(person, 'id'),
                          child: Text(
                            textField(person, 'display_name'),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    validator: (value) => value == null
                        ? (widget.repayment
                              ? 'Chọn người đã hoàn.'
                              : 'Chọn người đã trả.')
                        : null,
                    onChanged: _busy
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() {
                                if (_payer != value) _recipient = null;
                                _payer = value;
                              });
                            }
                          },
                  ),
                if (!widget.repayment) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('group-expense-note'),
                    controller: _note,
                    maxLength: 500,
                    minLines: 1,
                    maxLines: 3,
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      labelText: 'Ghi chú (tùy chọn)',
                      hintText: 'Ví dụ: Lượt taxi chiều về',
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (widget.repayment)
                  DropdownButtonFormField<String>(
                    style: Theme.of(context).textTheme.bodyLarge,
                    key: ValueKey('group-settlement-recipient-$_payer'),
                    initialValue: _recipient,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Người nhận'),
                    items: [
                      for (final person in recipients)
                        DropdownMenuItem(
                          value: textField(person, 'id'),
                          child: Text(
                            textField(person, 'display_name'),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    validator: (value) =>
                        value == null ? 'Chọn người nhận.' : null,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() {
                            _recipient = value;
                            final suggested = _maxSettleable;
                            if (suggested != null &&
                                (_amount.text.trim().isEmpty ||
                                    (int.tryParse(_amount.text) ?? 0) >
                                        suggested)) {
                              _amount.text = '$suggested';
                            }
                          }),
                  )
                else ...[
                  Text(
                    _fromFund ? 'Chia khoản chi cho' : 'Chia đều cho',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  if (_included.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _fromFund
                            ? 'Trừ vào quỹ chung, không cộng nợ cá nhân.'
                            : 'Số tiền bên cạnh từng người là phần được chia dự kiến.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  for (final person in _eligible)
                    CheckboxListTile(
                      key: ValueKey('split-${person['id']}'),
                      subtitle: shares.containsKey(person['id'])
                          ? Text(
                              moneyVnd(shares[person['id']]!),
                              style: TextStyle(
                                color: context.mvp3.accent,
                                fontWeight: FontWeight.w600,
                              ),
                            )
                          : null,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _included.contains(person['id']),
                      title: Text(textField(person, 'display_name')),
                      onChanged: _busy
                          ? null
                          : (selected) => setState(() {
                              final id = textField(person, 'id');
                              if (selected == true) {
                                _included.add(id);
                              } else {
                                _included.remove(id);
                              }
                            }),
                    ),
                ],
                if (_failure case String failure) ...[
                  const SizedBox(height: 10),
                  AppInlineAlert(
                    message: failure,
                    onDismiss: () => setState(() => _failure = null),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  key: const Key('save-group-expense'),
                  onPressed: _busy ? null : _submit,
                  child: Text(
                    _busy
                        ? 'Đang lưu…'
                        : widget.repayment
                        ? 'Ghi đã hoàn'
                        : 'Lưu khoản chi',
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

class _GroupExpenseDetails extends StatefulWidget {
  const _GroupExpenseDetails({required this.group, required this.item});
  final GroupState group;
  final Json item;

  @override
  State<_GroupExpenseDetails> createState() => _GroupExpenseDetailsState();
}

class _GroupExpenseDetailsState extends State<_GroupExpenseDetails> {
  late Future<Json> _history = _load();

  Future<Json> _load() => widget.group.repository.get(
    widget.group.tripId,
    '/expenses/${widget.item['id']}/history',
  );

  @override
  Widget build(BuildContext context) {
    final expense = widget.item;
    final group = widget.group;
    final portions = jsonObject(expense['split']);
    final contribution = expense['kind'] == 'contribution';
    final fromFund = expense['source'] == 'fund' && !contribution;
    final payer = group.name(textField(expense, 'payer_id'));
    final note = textField(expense, 'note');
    return Scaffold(
      appBar: AppBar(title: Text(textField(expense, 'label'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              moneyVnd(integerField(expense, 'amount_vnd')),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            Text(
              contribution
                  ? '${expense['method'] == 'demo' ? 'Mô phỏng đóng quỹ của' : 'Người đóng'} $payer'
                  : fromFund
                  ? 'Đã trả từ quỹ chung'
                  : '$payer đã trả',
            ),
            if (note.isNotEmpty) ...[const SizedBox(height: 8), Text(note)],
            const SizedBox(height: 16),
            if (!contribution && expense['kind'] != 'settlement') ...[
              Text(
                'Phần của từng người',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              for (final portion in portions.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(group.name(portion.key)),
                  subtitle: Text(moneyVnd((portion.value as num).round())),
                ),
              const Divider(),
            ],
            Text(
              'Lịch sử thay đổi',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            FutureBuilder(
              future: _history,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LinearProgressIndicator();
                }
                if (snapshot.hasError) {
                  return GroupProblem(
                    message: groupError(snapshot.error!),
                    onRetry: () {
                      final history = _load();
                      setState(() {
                        _history = history;
                      });
                    },
                  );
                }
                final entries = jsonObjects(snapshot.data?['items']);
                if (entries.isEmpty) return const Text('Chưa có thay đổi.');
                return Column(
                  children: [
                    for (final entry in entries)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(switch (entry['action']) {
                          'create' || 'created' => 'Đã thêm',
                          'delete' || 'deleted' => 'Đã xóa',
                          _ => 'Đã sửa',
                        }),
                        subtitle: Text(
                          groupDate(textField(entry, 'created_at')),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
