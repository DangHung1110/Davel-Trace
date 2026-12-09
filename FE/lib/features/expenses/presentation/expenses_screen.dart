import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app_state.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({
    super.key,
    required this.state,
    this.onOpenTrips,
    this.onOpenGroupExpenses,
  });
  final AppState state;
  final VoidCallback? onOpenTrips;
  final VoidCallback? onOpenGroupExpenses;

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

enum _ExpenseAction { edit, delete }

class _ExpensesScreenState extends State<ExpensesScreen> {
  String _category = 'all';
  String _date = 'all';

  Future<void> _edit({ExpenseItem? expense}) async {
    if (widget.state.activeTrip == null) return;
    final data = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => ExpenseEditor(
        expense: expense,
        initialDate: widget.state.selectedTripDate,
      ),
    );
    if (data == null || !mounted) return;
    try {
      await widget.state.saveExpense(existing: expense, data: data);
    } catch (_) {
      if (mounted) _error(widget.state.errorMessage);
    }
  }

  Future<void> _delete(ExpenseItem expense) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa khoản chi?'),
        content: Text('${expense.label} · ${moneyVnd(expense.amountVnd)}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa khoản chi'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.state.deleteExpense(expense);
    } catch (_) {
      if (mounted) _error(widget.state.errorMessage);
    }
  }

  Future<void> _export() async {
    try {
      final payload = await widget.state.exportExpenses(
        date: _date == 'all' ? null : _date,
        category: _category == 'all' ? null : _category,
      );
      await Clipboard.setData(
        ClipboardData(
          text: const JsonEncoder.withIndent('  ').convert(payload),
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã sao chép dữ liệu chi tiêu.')),
        );
      }
    } catch (_) {
      if (mounted) _error(widget.state.errorMessage);
    }
  }

  void _error(String? message) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message ?? 'Không thể hoàn tất thao tác.')),
  );

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final trip = state.activeTrip;
    final summary = state.expenseSummary;
    final pendingSync =
        state.syncStatus?.usingStaleCache == true ||
        (state.syncStatus?.pendingCount ?? 0) > 0;
    final visible = state.expenses.where((expense) {
      final expenseDate =
          '${expense.spentAt.year.toString().padLeft(4, '0')}-${expense.spentAt.month.toString().padLeft(2, '0')}-${expense.spentAt.day.toString().padLeft(2, '0')}';
      return (_category == 'all' || expense.category == _category) &&
          (_date == 'all' || expenseDate == _date);
    }).toList();
    final progress = summary.budgetVnd == 0
        ? 0.0
        : (summary.spentVnd / summary.budgetVnd).clamp(0.0, 1.0);
    final percent = (progress * 100).round();
    final text = Theme.of(context).textTheme;
    return Material(
      color: AppColors.canvas,
      child: Column(
        children: [
          AppHeader(
            compact: true,
            section: widget.onOpenGroupExpenses == null
                ? 'Chi tiêu'
                : 'Chi tiêu cá nhân',
            trailing: TextButton(
              onPressed: widget.onOpenTrips,
              child: const Text('Đổi chuyến'),
            ),
          ),
          Expanded(
            child: trip == null
                ? _NoTripExpense(
                    onOpenTrips: widget.onOpenTrips,
                    onOpenGroupExpenses: widget.onOpenGroupExpenses,
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                    children: [
                      if (widget.onOpenGroupExpenses != null) ...[
                        SurfaceCard(
                          padding: EdgeInsets.zero,
                          child: GroupedActionRow(
                            key: const Key('open-group-expenses-from-tab'),
                            icon: Icons.groups_rounded,
                            iconBackground: AppColors.tertiarySoft,
                            iconColor: AppColors.tertiary,
                            title: 'Quỹ và chi tiêu nhóm',
                            subtitle: 'Góp quỹ chung và chia tiền ứng trước',
                            onTap: widget.onOpenGroupExpenses,
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      Text('Ngân sách của bạn', style: text.headlineMedium),
                      const SizedBox(height: 3),
                      Text(trip.title, style: text.bodyMedium),
                      const SizedBox(height: 12),
                      if (state.isDemoManagement || pendingSync) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.warningSoft,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFFDE68A)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.info_outline_rounded,
                                size: 16,
                                color: AppColors.warning,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  state.isDemoManagement
                                      ? 'Khoản chi thử chỉ được lưu trên thiết bị trong phiên này.'
                                      : 'Thay đổi chi tiêu sẽ được lưu vào tài khoản khi kết nối lại.',
                                  key: const Key('expense-source-status'),
                                  style: text.bodySmall?.copyWith(
                                    color: AppColors.warning,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      HeroBannerCard(
                        radius: 20,
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Tổng ngân sách',
                                    style: text.bodySmall?.copyWith(
                                      color: Colors.white.withValues(
                                        alpha: 0.84,
                                      ),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                StatusPill(
                                  label: summary.alert == '100'
                                      ? 'Vượt mức'
                                      : '$percent% đã dùng',
                                  background: summary.alert == '100'
                                      ? AppColors.error
                                      : Colors.white.withValues(alpha: 0.18),
                                  foreground: Colors.white,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              moneyVnd(summary.budgetVnd),
                              style: AppTheme.numeric(
                                const TextStyle(
                                  color: Colors.white,
                                  fontSize: 28,
                                  height: 1.15,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.6,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Đã chi ${moneyVnd(summary.spentVnd)}',
                              style: AppTheme.numeric(
                                TextStyle(
                                  color: Colors.white.withValues(alpha: 0.88),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: progress,
                                semanticsLabel: 'Ngân sách đã sử dụng',
                                minHeight: 7,
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.22,
                                ),
                                color: summary.alert == '100'
                                    ? const Color(0xFFFDA4AF)
                                    : Colors.white,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              height: 1,
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                            const SizedBox(height: 14),
                            _BudgetMetrics(
                              remainingVnd: summary.remainingVnd,
                              averageVnd: summary.averageVnd,
                            ),
                          ],
                        ),
                      ),
                      if (summary.alert != 'none') ...[
                        const SizedBox(height: 12),
                        SurfaceCard(
                          color: summary.alert == '100'
                              ? AppColors.errorSoft
                              : AppColors.warningSoft,
                          borderColor: summary.alert == '100'
                              ? const Color(0xFFFECDD3)
                              : const Color(0xFFFDE68A),
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Icon(
                                Icons.notifications_active_rounded,
                                color: summary.alert == '100'
                                    ? AppColors.error
                                    : AppColors.warning,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  summary.alert == '100'
                                      ? 'Bạn đã chạm hoặc vượt ngân sách.'
                                      : 'Bạn đã dùng hơn 80% ngân sách.',
                                  style: text.bodySmall?.copyWith(
                                    color: AppColors.ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _FilterPill(
                              label: 'Mọi ngày',
                              selected: _date == 'all',
                              onSelected: () => setState(() => _date = 'all'),
                            ),
                            ...state.tripDates.map((date) {
                              final key =
                                  '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
                              return _FilterPill(
                                label: '${date.day}/${date.month}',
                                selected: _date == key,
                                onSelected: () => setState(() => _date = key),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children:
                              {
                                'all': 'Tất cả',
                                'food': 'Ăn uống',
                                'ticket': 'Vé',
                                'transport': 'Di chuyển',
                                'accommodation': 'Lưu trú',
                                'shopping': 'Mua sắm',
                                'other': 'Khác',
                              }.entries.map((entry) {
                                return _FilterPill(
                                  label: entry.value,
                                  selected: _category == entry.key,
                                  onSelected: () =>
                                      setState(() => _category = entry.key),
                                );
                              }).toList(),
                        ),
                      ),
                      const SizedBox(height: 18),
                      SectionHeader(
                        title: 'Chi tiết khoản chi',
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            StatusPill(
                              label: '${visible.length} mục',
                              background: AppColors.surfaceLow,
                              foreground: AppColors.muted,
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              key: const Key('export-expenses-button'),
                              tooltip: 'Sao chép dữ liệu chi tiêu',
                              onPressed: state.isMutating ? null : _export,
                              icon: const Icon(
                                Icons.ios_share_rounded,
                                size: 19,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (visible.isEmpty)
                        SurfaceCard(
                          color: AppColors.surfaceLow,
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              const IconBadge(
                                icon: Icons.receipt_long_rounded,
                                background: AppColors.surface,
                                foreground: AppColors.subtle,
                                size: 40,
                                iconSize: 20,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Chưa có khoản chi trong nhóm này.',
                                  style: text.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        ...visible.map((expense) {
                          final (catBg, catFg) = _categoryColors(
                            expense.category,
                          );
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: SurfaceCard(
                              elevated: true,
                              padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                              child: Row(
                                children: [
                                  IconBadge(
                                    icon: _icon(expense.category),
                                    background: catBg,
                                    foreground: catFg,
                                    size: 42,
                                    iconSize: 20,
                                    radius: 13,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          expense.label,
                                          style: text.titleSmall?.copyWith(
                                            fontSize: 14.5,
                                            color: AppColors.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${_categoryLabel(expense.category)} · ${expense.spentAt.day}/${expense.spentAt.month}',
                                          style: AppTheme.numeric(
                                            text.bodySmall,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      moneyVnd(expense.amountVnd),
                                      textAlign: TextAlign.end,
                                      style: AppTheme.numeric(
                                        text.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.ink,
                                        ),
                                      ),
                                    ),
                                  ),
                                  PopupMenuButton<_ExpenseAction>(
                                    tooltip: 'Tùy chọn khoản chi',
                                    enabled: !state.isMutating,
                                    onSelected: (action) async {
                                      switch (action) {
                                        case _ExpenseAction.edit:
                                          await _edit(expense: expense);
                                        case _ExpenseAction.delete:
                                          await _delete(expense);
                                      }
                                    },
                                    itemBuilder: (context) => const [
                                      PopupMenuItem(
                                        value: _ExpenseAction.edit,
                                        child: Text('Sửa khoản chi'),
                                      ),
                                      PopupMenuItem(
                                        value: _ExpenseAction.delete,
                                        child: Text('Xóa khoản chi'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
          ),
          if (trip != null)
            StickyBottomBar(
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('add-expense-button'),
                  onPressed: state.isMutating ? null : () => _edit(),
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: const Text('Thêm khoản chi'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.surface,
      side: BorderSide(
        color: selected ? AppColors.primary : AppColors.outlineStrong,
      ),
      labelStyle: TextStyle(
        fontFamily: 'Be Vietnam Pro',
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: selected ? Colors.white : AppColors.ink,
      ),
      onSelected: (_) => onSelected(),
    ),
  );
}

class _BudgetMetrics extends StatelessWidget {
  const _BudgetMetrics({required this.remainingVnd, required this.averageVnd});

  final int remainingVnd;
  final int averageVnd;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: _BudgetMetric(label: 'Còn lại', value: moneyVnd(remainingVnd)),
      ),
      Container(
        width: 1,
        height: 34,
        margin: const EdgeInsets.symmetric(horizontal: 12),
        color: Colors.white.withValues(alpha: 0.16),
      ),
      Expanded(
        child: _BudgetMetric(
          label: 'Chi trung bình',
          value: moneyVnd(averageVnd),
        ),
      ),
    ],
  );
}

class _BudgetMetric extends StatelessWidget {
  const _BudgetMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.78),
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTheme.numeric(
          const TextStyle(
            color: Colors.white,
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

class _NoTripExpense extends StatelessWidget {
  const _NoTripExpense({this.onOpenTrips, this.onOpenGroupExpenses});
  final VoidCallback? onOpenTrips;
  final VoidCallback? onOpenGroupExpenses;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      if (onOpenGroupExpenses != null) ...[
        SurfaceCard(
          padding: EdgeInsets.zero,
          child: GroupedActionRow(
            key: const Key('open-group-expenses-from-tab'),
            icon: Icons.groups_rounded,
            iconBackground: AppColors.tertiarySoft,
            iconColor: AppColors.tertiary,
            title: 'Quỹ và chi tiêu nhóm',
            subtitle: 'Góp quỹ chung và chia tiền ứng trước',
            onTap: onOpenGroupExpenses,
          ),
        ),
        const SizedBox(height: 16),
      ],
      SurfaceCard(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const IconBadge(
              icon: Icons.account_balance_wallet_outlined,
              size: 54,
              iconSize: 26,
              radius: 16,
            ),
            const SizedBox(height: 14),
            Text(
              'Chọn chuyến đi để xem chi tiêu.',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onOpenTrips,
                child: const Text('Chọn chuyến đi'),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class ExpenseEditor extends StatefulWidget {
  const ExpenseEditor({super.key, this.expense, this.initialDate});
  final ExpenseItem? expense;
  final DateTime? initialDate;

  @override
  State<ExpenseEditor> createState() => _ExpenseEditorState();
}

class _ExpenseEditorState extends State<ExpenseEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _label;
  late final TextEditingController _amount;
  late final TextEditingController _notes;
  late String _category;
  late DateTime _spentAt;

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.expense?.label ?? '');
    _amount = TextEditingController(text: '${widget.expense?.amountVnd ?? ''}');
    _notes = TextEditingController(text: widget.expense?.notes ?? '');
    _category = widget.expense?.category ?? 'food';
    _spentAt = widget.expense?.spentAt ?? widget.initialDate ?? DateTime.now();
  }

  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, {
      'label': _label.text.trim(),
      'amount_vnd': int.parse(_amount.text),
      'category': _category,
      'spent_at': _spentAt.toIso8601String(),
      'notes': _notes.text.trim(),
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
              widget.expense == null ? 'Thêm khoản chi' : 'Sửa khoản chi',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('expense-title-field'),
              controller: _label,
              decoration: const InputDecoration(labelText: 'Nội dung'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Nhập nội dung'
                  : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              key: const Key('expense-amount-field'),
              controller: _amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Số tiền (VND)'),
              validator: (value) {
                final amount = int.tryParse(value ?? '');
                return amount == null || amount <= 0
                    ? 'Nhập số tiền lớn hơn 0'
                    : null;
              },
            ),
            const SizedBox(height: 10),
            SurfaceCard(
              color: AppColors.surfaceLow,
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(
                  Icons.calendar_today_rounded,
                  color: AppColors.primary,
                ),
                title: const Text('Ngày chi'),
                subtitle: Text(
                  '${_spentAt.day}/${_spentAt.month}/${_spentAt.year}',
                ),
                trailing: const Icon(
                  Icons.edit_calendar_rounded,
                  color: AppColors.muted,
                ),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _spentAt,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) {
                    setState(
                      () => _spentAt = DateTime(
                        picked.year,
                        picked.month,
                        picked.day,
                        _spentAt.hour,
                        _spentAt.minute,
                      ),
                    );
                  }
                },
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Nhóm chi'),
              items: const [
                DropdownMenuItem(value: 'food', child: Text('Ăn uống')),
                DropdownMenuItem(value: 'ticket', child: Text('Vé')),
                DropdownMenuItem(value: 'transport', child: Text('Di chuyển')),
                DropdownMenuItem(
                  value: 'accommodation',
                  child: Text('Lưu trú'),
                ),
                DropdownMenuItem(value: 'shopping', child: Text('Mua sắm')),
                DropdownMenuItem(value: 'other', child: Text('Khác')),
              ],
              onChanged: (value) => setState(() => _category = value!),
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
                key: const Key('save-expense-button'),
                onPressed: _save,
                child: const Text('Lưu khoản chi'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

IconData _icon(String category) => switch (category) {
  'food' => Icons.restaurant_rounded,
  'ticket' => Icons.local_activity_rounded,
  'transport' => Icons.directions_car_rounded,
  'accommodation' => Icons.hotel_rounded,
  'shopping' => Icons.shopping_bag_rounded,
  _ => Icons.receipt_long_rounded,
};

(Color, Color) _categoryColors(String category) => switch (category) {
  'food' => (AppColors.secondarySoft, AppColors.secondary),
  'ticket' => (const Color(0xFFF3E8FF), const Color(0xFF7E22CE)),
  'transport' => (AppColors.tertiarySoft, AppColors.tertiary),
  'accommodation' => (AppColors.sand, AppColors.primary),
  'shopping' => (AppColors.errorSoft, AppColors.error),
  _ => (AppColors.surfaceLow, AppColors.muted),
};

String _categoryLabel(String category) => switch (category) {
  'food' => 'Ăn uống',
  'ticket' => 'Vé',
  'transport' => 'Di chuyển',
  'accommodation' => 'Lưu trú',
  'shopping' => 'Mua sắm',
  _ => 'Khác',
};
