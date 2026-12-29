import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app_state.dart';
import '../../../shared/widgets/app_alerts.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/mvp3_components.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';
import '../../planning/domain/models.dart';

DateTime _vnDate(DateTime dt) =>
    dt.toUtc().add(const Duration(hours: 7));

String _vnIsoDate(DateTime dt) {
  final local = _vnDate(dt);
  return '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
}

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
  String? _lastTripId;

  Future<void> _edit({
    ExpenseItem? expense,
    String? initialLabel,
    int? initialAmount,
    String? initialCategory,
  }) async {
    final trip = widget.state.activeTrip;
    if (trip == null) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => ExpenseEditor(
        expense: expense,
        initialLabel: initialLabel,
        initialAmount: initialAmount,
        initialCategory: initialCategory,
        initialDate: widget.state.selectedTripDate,
        firstDate: trip.startDate,
        lastDate: trip.endDate,
        onSave: (data) =>
            widget.state.saveExpense(existing: expense, data: data),
        errorMessage: () => widget.state.errorMessage,
      ),
    );
    if (saved == true && mounted) {
      showAppSuccess(
        context,
        expense == null ? 'Đã thêm khoản chi mới.' : 'Đã cập nhật khoản chi.',
      );
    }
  }

  Future<void> _delete(ExpenseItem expense) async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xóa khoản chi?'),
        content: Text('${expense.label} · ${moneyVnd(expense.amountVnd)}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Xóa khoản chi'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.state.deleteExpense(expense);
      if (mounted) {
        showAppSuccess(context, 'Đã xóa khoản chi "${expense.label}".');
      }
    } catch (_) {
      if (mounted) _error(widget.state.errorMessage);
    }
  }

  Future<void> _export() async {
    final trip = widget.state.activeTrip;
    if (trip == null) return;
    try {
      final payload = await widget.state.exportExpenses(
        date: _date == 'all' ? null : _date,
        category: _category == 'all' ? null : _category,
      );
      final items = (payload['items'] as List? ?? const [])
          .whereType<Map>()
          .toList();
      final summary = payload['summary'] as Map?;
      final spent = (summary?['spent_vnd'] as num?)?.round() ?? 0;
      final buffer = StringBuffer()
        ..writeln('Tổng hợp chi tiêu — ${trip.title}')
        ..writeln(
          'Tổng đã chi: ${moneyVnd(spent)} (${items.length} khoản chi)',
        );
      if (_date != 'all') buffer.writeln('Ngày lọc: $_date');
      if (_category != 'all') {
        buffer.writeln('Danh mục: ${_categoryLabel(_category)}');
      }
      if (items.isNotEmpty) {
        buffer.writeln();
        for (final item in items) {
          final rawDate = DateTime.tryParse(item['spent_at']?.toString() ?? '');
          final local = rawDate == null ? null : _vnDate(rawDate);
          final dayText = local == null
              ? ''
              : '${local.day}/${local.month}/${local.year} · ';
          final amount = (item['amount_vnd'] as num?)?.round() ?? 0;
          final cat = _categoryLabel(item['category']?.toString() ?? 'other');
          buffer.writeln(
            '- $dayText${item['label']} ($cat): ${moneyVnd(amount)}',
          );
        }
      }
      await Clipboard.setData(ClipboardData(text: buffer.toString().trim()));
      if (mounted) {
        showAppSuccess(context, 'Đã sao chép bảng tổng hợp chi tiêu.');
      }
    } catch (_) {
      if (mounted) _error(widget.state.errorMessage);
    }
  }

  void _error(String? message) =>
      showAppError(context, message ?? 'Không thể hoàn tất thao tác.');

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final trip = state.activeTrip;
    if (_lastTripId != trip?.id) {
      _lastTripId = trip?.id;
      _category = 'all';
      _date = 'all';
    }
    final summary = state.expenseSummary;
    final savedPlan = state.activeSavedPlan?.plan;
    final plannedTotal = savedPlan?.totalCost ?? 0;
    final showPlannedHero = summary.spentVnd == 0 && plannedTotal > 0;
    final displayedSpend = showPlannedHero ? plannedTotal : summary.spentVnd;
    final displayedRemaining = summary.budgetVnd - displayedSpend;
    final canMutate =
        trip != null &&
        (state.isDemoManagement || trip.status == 'available');
    final pendingSync =
        state.syncStatus?.usingStaleCache == true ||
        (state.syncStatus?.pendingCount ?? 0) > 0;
    final visible = state.expenses.where((expense) {
      final expenseDate = _vnIsoDate(expense.spentAt);
      return (_category == 'all' || expense.category == _category) &&
          (_date == 'all' || expenseDate == _date);
    }).toList();
    final t = context.mvp3;
    final progress = summary.budgetVnd == 0
        ? (displayedSpend > 0 ? 1.0 : 0.0)
        : (displayedSpend / summary.budgetVnd);
    final plannedBreakdown = savedPlan != null && plannedTotal > 0
        ? _plannedCategoryBreakdown(
            savedPlan,
            state.mapPlaces,
            travelers: trip?.travelers ?? 1,
          )
        : const <String, int>{};
    final text = Theme.of(context).textTheme;
    return Material(
      color: t.paper,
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
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                    children: [
                      if (widget.onOpenGroupExpenses != null) ...[
                        SurfaceCard(
                          padding: EdgeInsets.zero,
                          child: GroupedActionRow(
                            key: const Key('open-group-expenses-from-tab'),
                            icon: Icons.groups_rounded,
                            iconBackground: t.toneAt(2).background,
                            iconColor: t.toneAt(2).foreground,
                            title: 'Quỹ và chi tiêu nhóm',
                            subtitle: 'Góp quỹ chung và chia tiền ứng trước',
                            onTap: widget.onOpenGroupExpenses,
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (state.isDemoManagement || pendingSync) ...[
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
                                  state.isDemoManagement
                                      ? 'Khoản chi thử chỉ được lưu trên thiết bị trong phiên này.'
                                      : 'Thay đổi chi tiêu sẽ được lưu vào tài khoản khi kết nối lại.',
                                  key: const Key('expense-source-status'),
                                  style: text.bodySmall?.copyWith(
                                    color: t.toneAt(3).foreground,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Mvp3BudgetCard(
                        key: const Key('expenses-budget-card'),
                        caption: showPlannedHero
                            ? 'Dự kiến theo lịch đã chốt · ${trip.title}'
                            : 'Đã chi · ${trip.title}',
                        spentText: moneyVnd(displayedSpend),
                        unit: '',
                        remainingText: summary.budgetVnd <= 0
                            ? 'Chưa đặt hạn mức'
                            : displayedRemaining >= 0
                            ? 'Còn ${moneyVnd(displayedRemaining)}'
                            : 'Vượt ${moneyVnd(displayedRemaining.abs())}',
                        ratio: progress,
                        footnote: showPlannedHero
                            ? 'Tự động cập nhật từ lịch đã chốt · Thực tế đã ghi: 0 đ'
                            : (plannedTotal > 0
                                  ? 'Dự kiến theo lịch đã chốt: ${moneyVnd(plannedTotal)}'
                                  : null),
                      ),
                      if (savedPlan != null && plannedTotal > 0) ...[
                        const SizedBox(height: 12),
                        SurfaceCard(
                          key: const Key('accepted-plan-expense-card'),
                          color: t.ground,
                          radius: 14,
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              IconBadge(
                                icon: Icons.event_available_rounded,
                                background: t.soft,
                                foreground: t.accent,
                                size: 40,
                                iconSize: 20,
                                radius: 12,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Tổng dự kiến lịch đã chốt',
                                      style: text.titleSmall?.copyWith(
                                        fontSize: 14,
                                        color: t.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${moneyVnd(plannedTotal)} · ${savedPlan.activities.length} điểm tham quan',
                                      style: AppTheme.numeric(
                                        text.bodySmall?.copyWith(
                                          color: t.accent,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (canMutate) ...[
                                const SizedBox(width: 8),
                                TextButton(
                                  key: const Key('record-planned-expense-button'),
                                  onPressed: state.isMutating
                                      ? null
                                      : () => _edit(
                                          initialLabel:
                                              'Chi phí lịch ${trip.title}',
                                          initialAmount: plannedTotal,
                                          initialCategory: 'other',
                                        ),
                                  child: const Text('Ghi thực tế'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Mvp3SectionHeading(
                        title: showPlannedHero
                            ? 'Dự kiến theo danh mục'
                            : 'Theo danh mục',
                        trailingText: summary.budgetVnd > 0
                            ? '${moneyVnd(summary.budgetVnd)} dự chi'
                            : 'Chưa đặt dự chi',
                      ),
                      SurfaceCard(
                        color: t.ground,
                        radius: 14,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: _Mvp3CategoryBreakdown(
                          expenses: state.expenses,
                          plannedTotals: showPlannedHero
                              ? plannedBreakdown
                              : null,
                        ),
                      ),
                      if (summary.alert != 'none') ...[
                        const SizedBox(height: 12),
                        SurfaceCard(
                          color: summary.alert == '100'
                              ? t.errorSoft
                              : t.toneAt(3).background,
                          borderColor: Colors.transparent,
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Icon(
                                Icons.notifications_active_rounded,
                                color: summary.alert == '100'
                                    ? t.error
                                    : t.toneAt(3).foreground,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  summary.alert == '100'
                                      ? 'Bạn đã chạm hoặc vượt ngân sách.'
                                      : 'Bạn đã dùng hơn 80% ngân sách.',
                                  style: text.bodySmall?.copyWith(
                                    color: t.ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      _DateSegmentBar(
                        selected: _date,
                        dates: state.tripDates,
                        onSelect: (value) => setState(() => _date = value),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: {
                          'all': 'Tất cả',
                          'food': 'Ăn uống',
                          'ticket': 'Vé',
                          'transport': 'Di chuyển',
                          'accommodation': 'Lưu trú',
                          'shopping': 'Mua sắm',
                          'other': 'Khác',
                        }.entries
                            .map(
                              (entry) => _FilterPill(
                                label: entry.value,
                                selected: _category == entry.key,
                                onSelected: () =>
                                    setState(() => _category = entry.key),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 18),
                      SectionHeader(
                        title: 'Chi tiết khoản chi',
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            StatusPill(
                              label: '${visible.length} mục',
                              background: t.ground,
                              foreground: t.muted,
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              key: const Key('export-expenses-button'),
                              tooltip: 'Sao chép dữ liệu chi tiêu',
                              onPressed: state.isMutating ? null : _export,
                              icon: Icon(
                                Icons.ios_share_rounded,
                                size: 19,
                                color: t.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (visible.isEmpty)
                        SurfaceCard(
                          color: t.ground,
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              IconBadge(
                                icon: Icons.receipt_long_rounded,
                                background: t.paper,
                                foreground: t.muted,
                                size: 40,
                                iconSize: 20,
                              ),
                              const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Chưa có khoản chi ở mục này.',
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
                            final localSpentAt = _vnDate(expense.spentAt);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: SurfaceCard(
                                elevated: true,
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  12,
                                  6,
                                  12,
                                ),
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
                                              color: t.ink,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${_categoryLabel(expense.category)} · ${localSpentAt.day}/${localSpentAt.month}',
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
                                            color: t.ink,
                                          ),
                                        ),
                                      ),
                                    ),
                                    PopupMenuButton<_ExpenseAction>(
                                      tooltip: 'Tùy chọn khoản chi',
                                      enabled: canMutate && !state.isMutating,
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
                      const SizedBox(height: 16),
                      Center(
                        child: FilledButton.icon(
                          key: const Key('add-expense-button'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 46),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 12,
                            ),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: !canMutate || state.isMutating
                              ? null
                              : () => _edit(),
                          icon: const Icon(
                            Icons.receipt_long_rounded,
                            size: 19,
                          ),
                          label: const Text('Thêm khoản chi'),
                        ),
                      ),
                      const SizedBox(height: 84),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _DateSegmentBar extends StatelessWidget {
  const _DateSegmentBar({
    required this.selected,
    required this.dates,
    required this.onSelect,
  });

  final String selected;
  final List<DateTime> dates;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final items = <(String, String)>[
      ('all', 'Mọi ngày'),
      for (final date in dates)
        (
          '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
          '${date.day}/${date.month}',
        ),
    ];
    Widget buildTab(String key, String label, {required bool expand}) {
      final active = selected == key;
      final tab = Material(
        color: active ? t.paper : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        elevation: active && !t.isDark ? 1 : 0,
        shadowColor: Colors.black12,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => onSelect(key),
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            alignment: Alignment.center,
            decoration: active && t.isDark
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: t.line),
                  )
                : null,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.numeric(
                TextStyle(
                  fontFamily: 'Be Vietnam Pro',
                  fontSize: 12.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active ? t.ink : t.muted,
                ),
              ),
            ),
          ),
        ),
      );
      return expand ? Expanded(child: tab) : tab;
    }

    final useEqual =
        items.length <= 4 && MediaQuery.textScalerOf(context).scale(14) <= 18;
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
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  buildTab(items[i].$1, items[i].$2, expand: true),
                ],
              ],
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    buildTab(items[i].$1, items[i].$2, expand: false),
                  ],
                ],
              ),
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
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Material(
      color: selected ? t.soft : t.paper,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected ? t.accent.withValues(alpha: 0.42) : t.line,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onSelected,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Be Vietnam Pro',
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? t.accent : t.muted,
            ),
          ),
        ),
      ),
    );
  }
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
  const ExpenseEditor({
    super.key,
    this.expense,
    this.initialLabel,
    this.initialAmount,
    this.initialCategory,
    this.initialDate,
    this.firstDate,
    this.lastDate,
    this.onSave,
    this.errorMessage,
  });
  final ExpenseItem? expense;
  final String? initialLabel;
  final int? initialAmount;
  final String? initialCategory;
  final DateTime? initialDate;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final Future<void> Function(Map<String, dynamic> data)? onSave;
  final String? Function()? errorMessage;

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
  bool _saving = false;
  String? _saveError;

  DateTime _clampDate(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    final minDay = widget.firstDate == null
        ? null
        : DateTime(
            widget.firstDate!.year,
            widget.firstDate!.month,
            widget.firstDate!.day,
          );
    final maxDay = widget.lastDate == null
        ? null
        : DateTime(
            widget.lastDate!.year,
            widget.lastDate!.month,
            widget.lastDate!.day,
          );
    if (minDay != null && day.isBefore(minDay)) return minDay;
    if (maxDay != null && day.isAfter(maxDay)) return maxDay;
    return day;
  }

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(
      text: widget.expense?.label ?? widget.initialLabel ?? '',
    );
    _amount = TextEditingController(
      text: widget.expense != null
          ? '${widget.expense!.amountVnd}'
          : (widget.initialAmount != null ? '${widget.initialAmount}' : ''),
    );
    _notes = TextEditingController(text: widget.expense?.notes ?? '');
    _category = widget.expense?.category ?? widget.initialCategory ?? 'food';
    final rawDate = widget.expense != null
        ? _vnDate(widget.expense!.spentAt)
        : (widget.initialDate ?? DateTime.now());
    _spentAt = _clampDate(rawDate);
  }

  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    String pad(int n) => n.toString().padLeft(2, '0');
    final payload = <String, dynamic>{
      'label': _label.text.trim(),
      'amount_vnd': int.parse(_amount.text.trim()),
      'category': _category,
      // Anchor at midday +07:00 so UTC storage never shifts across calendar day.
      'spent_at':
          '${_spentAt.year.toString().padLeft(4, '0')}-${pad(_spentAt.month)}-${pad(_spentAt.day)}T12:00:00+07:00',
      'notes': _notes.text.trim(),
    };
    final onSave = widget.onSave;
    if (onSave == null) {
      Navigator.pop(context, payload);
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await onSave(payload);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError =
              widget.errorMessage?.call() ??
              'Không thể lưu khoản chi lúc này. Hãy thử lại.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final first = widget.firstDate == null
        ? DateTime(2020)
        : DateTime(
            widget.firstDate!.year,
            widget.firstDate!.month,
            widget.firstDate!.day,
          );
    final last = widget.lastDate == null
        ? DateTime(2100)
        : DateTime(
            widget.lastDate!.year,
            widget.lastDate!.month,
            widget.lastDate!.day,
          );
    return Padding(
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
              if (_saveError != null) ...[
                AppInlineAlert(
                  message: _saveError!,
                  onDismiss: () => setState(() => _saveError = null),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                key: const Key('expense-title-field'),
                controller: _label,
                enabled: !_saving,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Nội dung',
                  counterText: '',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Nhập nội dung'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const Key('expense-amount-field'),
                controller: _amount,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 12,
                decoration: const InputDecoration(
                  labelText: 'Số tiền (VND)',
                  counterText: '',
                ),
                validator: (value) {
                  final amount = int.tryParse(value?.trim() ?? '');
                  if (amount == null || amount <= 0) {
                    return 'Nhập số tiền lớn hơn 0';
                  }
                  if (amount > 999999999999) {
                    return 'Số tiền tối đa là 999.999.999.999₫';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 10),
              SurfaceCard(
                color: t.ground,
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: Icon(
                    Icons.calendar_today_rounded,
                    color: t.accent,
                  ),
                  title: const Text('Ngày chi'),
                  subtitle: Text(
                    '${_spentAt.day}/${_spentAt.month}/${_spentAt.year}',
                  ),
                  trailing: Icon(
                    Icons.edit_calendar_rounded,
                    color: t.muted,
                  ),
                  onTap: _saving
                      ? null
                      : () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _clampDate(_spentAt),
                            firstDate: first,
                            lastDate: last.isBefore(first) ? first : last,
                          );
                          if (picked != null) {
                            setState(
                              () => _spentAt = DateTime(
                                picked.year,
                                picked.month,
                                picked.day,
                              ),
                            );
                          }
                        },
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                style: Theme.of(context).textTheme.bodyLarge,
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
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _category = value!),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _notes,
                enabled: !_saving,
                maxLength: 2000,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Ghi chú',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('save-expense-button'),
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Đang lưu…' : 'Lưu khoản chi'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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

Map<String, int> _plannedCategoryBreakdown(
  PlanAlternative plan,
  Map<String, PoiItem?> places, {
  int travelers = 1,
}) {
  final totals = <String, int>{
    'food': 0,
    'accommodation': 0,
    'transport': 0,
    'ticket': 0,
    'shopping': 0,
    'other': 0,
  };
  final party = travelers < 1 ? 1 : travelers;
  for (final fee in plan.accessFees) {
    final amount = (fee['vnd'] as num?)?.round() ?? 0;
    if (amount <= 0) continue;
    final kind = fee['kind']?.toString().toLowerCase() ?? '';
    final key = kind == 'transfer' || kind == 'boat' || kind == 'cable_car'
        ? 'transport'
        : 'ticket';
    totals[key] = (totals[key] ?? 0) + amount;
  }
  for (final activity in plan.activities) {
    final poiId = activity['poi_id']?.toString();
    final place = poiId == null ? null : places[poiId];
    final type = (activity['category'] ?? activity['type'] ?? place?.type ?? '')
        .toString()
        .toLowerCase();
    final rawFee =
        (activity['cost_vnd'] as num?)?.round() ??
        (activity['cost'] as num?)?.round() ??
        (place?.fee != null ? place!.fee! * party : 0);
    if (rawFee <= 0) continue;
    final key = switch (type) {
      'restaurant' || 'food' || 'eatery' || 'food_court' || 'cafe' || 'coffee' =>
        'food',
      'hotel' || 'lodging' || 'resort' || 'hostel' || 'homestay' =>
        'accommodation',
      'transport' || 'station' || 'pier' || 'bus_station' => 'transport',
      'market' || 'day_market' || 'night_market' || 'shopping' || 'mall' =>
        'shopping',
      _ => 'ticket',
    };
    totals[key] = (totals[key] ?? 0) + rawFee;
  }
  final allocated = totals.values.fold<int>(0, (sum, v) => sum + v);
  final delta = plan.totalCost - allocated;
  if (delta > 0) {
    final hasFood = plan.activities.any((a) {
      final poiId = a['poi_id']?.toString();
      final t = (a['category'] ?? a['type'] ?? places[poiId]?.type ?? '')
          .toString()
          .toLowerCase();
      return t.contains('food') ||
          t.contains('restaurant') ||
          t.contains('cafe') ||
          t.contains('coffee') ||
          t.contains('eatery');
    });
    final targetKey = hasFood ? 'food' : 'ticket';
    totals[targetKey] = (totals[targetKey] ?? 0) + delta;
  }
  return totals;
}

class _Mvp3CategoryBreakdown extends StatelessWidget {
  const _Mvp3CategoryBreakdown({required this.expenses, this.plannedTotals});
  final List<ExpenseItem> expenses;
  final Map<String, int>? plannedTotals;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final totals = <String, int>{
      'food': 0,
      'accommodation': 0,
      'transport': 0,
      'ticket': 0,
      'shopping': 0,
      'other': 0,
    };
    var grandTotal = 0;
    if (plannedTotals != null && expenses.isEmpty) {
      for (final entry in plannedTotals!.entries) {
        if (totals.containsKey(entry.key)) {
          totals[entry.key] = entry.value;
          grandTotal += entry.value;
        }
      }
    } else {
      for (final e in expenses) {
        grandTotal += e.amountVnd;
        final key = totals.containsKey(e.category) ? e.category : 'other';
        totals[key] = (totals[key] ?? 0) + e.amountVnd;
      }
    }
    final items = [
      ('food', 'Ăn uống', Mvp3Primitives.catFood),
      ('accommodation', 'Lưu trú', Mvp3Primitives.catStay),
      ('transport', 'Di chuyển', Mvp3Primitives.catTransport),
      ('ticket', 'Vé tham quan', Mvp3Primitives.catTicket),
      if (totals['shopping']! > 0) ('shopping', 'Mua sắm', AppColors.error),
      if (totals['other']! > 0) ('other', 'Khác', t.muted),
    ];
    return Column(
      children: [
        for (final (key, label, dotColor) in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: t.ink,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        grandTotal > 0
                            ? '${((totals[key]! * 100) / grandTotal).round()}%'
                            : '0%',
                        style: TextStyle(
                          color: t.muted,
                          fontSize: 12,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  moneyVnd(totals[key]!),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  style: TextStyle(
                    color: t.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
