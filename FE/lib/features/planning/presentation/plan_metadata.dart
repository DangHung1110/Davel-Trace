import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';
import '../domain/models.dart';
import '../domain/plan_days.dart';

class PlanMetadata extends StatelessWidget {
  const PlanMetadata({
    super.key,
    required this.plan,
    this.padding = EdgeInsets.zero,
  });

  final PlanAlternative plan;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final moves = <String, Map>{};
    for (final move in [
      ...plan.transfers,
      for (final leg in plan.segments)
        if (leg['transfers'] case final List rows) ...rows.whereType<Map>(),
    ]) {
      if (move['mode'] == 'cable_car' || move['mode'] == 'boat') {
        moves['${move['gateway'] ?? move['name']}:${move['mode']}:${move['runs']}'] =
            move;
      }
    }
    final outside = plan.activityMatches
        .where((row) => row['status'] == 'outside_areas')
        .map((row) => row['activity']?.toString())
        .whereType<String>()
        .toSet();
    final warnings = plan.warnings
        .where(
          (warning) =>
              outside.isEmpty ||
              (warning != 'outside_areas' &&
                  !warning.startsWith('khu vuc da chon khong co diem phu hop')),
        )
        .map(
          (warning) => switch (warning.trim()) {
            'outside_areas' => 'Một số mong muốn nằm ngoài khu vực đã chọn.',
            final text => text,
          },
        )
        .where((text) => text.isNotEmpty)
        .toSet();
    final day = plan.window['day'];
    final date = DateTime.tryParse(plan.window['date']?.toString() ?? '');
    final start = plan.window['start_time'];
    final gps = plan.gpsOrigin;
    final anchor = gps['anchor_name']?.toString();
    final anchorDistance = gps['anchor_m'];
    final distance = anchorDistance is num
        ? ' (cách khoảng ${anchorDistance.round()} m)'
        : '';

    final children = <Widget>[
      if (day != null || date != null || start != null)
        _MetaNotice(
          icon: Icons.schedule_rounded,
          color: AppColors.primary,
          background: AppColors.sand,
          child: Text(
            'Lập tiếp từ ${[if (day != null) 'Ngày $day', if (date != null) '${date.day}/${date.month}/${date.year}', if (start != null) '$start'].join(' · ')}',
            key: const Key('plan-window'),
            style: type.bodySmall?.copyWith(
              color: AppColors.primaryDark,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      if (gps.isNotEmpty)
        _MetaNotice(
          icon: gps['used'] == true
              ? Icons.my_location_rounded
              : Icons.location_off_outlined,
          color: gps['used'] == true ? AppColors.tertiary : AppColors.warning,
          background: gps['used'] == true
              ? AppColors.tertiarySoft
              : AppColors.warningSoft,
          child: Text(
            gps['used'] == true
                ? (anchor == null || anchor.isEmpty
                      ? 'Xuất phát từ vị trí GPS của bạn'
                      : 'Xuất phát từ vị trí GPS gần $anchor$distance')
                : 'Không dùng được vị trí GPS. Tuyến đi dùng điểm xuất phát dự phòng.',
            key: const Key('plan-gps-origin'),
            style: type.bodySmall?.copyWith(color: AppColors.ink),
          ),
        ),
      if (plan.accessFees.isNotEmpty)
        _MetaSection(
          icon: Icons.confirmation_number_outlined,
          title: 'Phụ phí đã gồm trong tổng dự kiến',
          children: [
            for (final fee in plan.accessFees)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  [
                    fee['name']?.toString() ?? 'Phí vào cửa',
                    if (fee['day'] case final num day)
                      'Ngày ${plan.calendarDay(day.toInt())}',
                    if (fee['vnd'] case final num amount)
                      '${fee['estimate'] == true ? 'Khoảng ' : ''}${moneyVnd(amount.round())}',
                    if (fee['travelers'] case final num travelers)
                      '${travelers.toInt()} người',
                  ].join(' · '),
                  style: AppTheme.numeric(
                    type.bodySmall?.copyWith(color: AppColors.ink),
                  ),
                ),
              ),
          ],
        ),
      if (moves.isNotEmpty)
        _MetaSection(
          icon: Icons.directions_boat_outlined,
          title: 'Chặng chuyển tiếp',
          children: [
            for (final move in moves.values)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  [
                    [
                      move['mode'] == 'boat' ? 'Cano' : 'Cáp treo',
                      if (move['name'] case final String name
                          when name.isNotEmpty)
                        name,
                      if (move['minutes'] case final num value)
                        '${value.toInt()} phút',
                    ].join(' · '),
                    if (move['runs'] case final String hours
                        when hours.isNotEmpty)
                      'Giờ hoạt động $hours',
                    if (move['go'] case final String go when go.isNotEmpty)
                      'Lượt đi $go',
                    if (move['back'] case final String back
                        when back.isNotEmpty)
                      'Lượt về $back',
                  ].join('\n'),
                  style: type.bodySmall?.copyWith(color: AppColors.ink),
                ),
              ),
          ],
        ),
      if (outside.isNotEmpty)
        _MetaNotice(
          icon: Icons.map_outlined,
          color: AppColors.warning,
          background: AppColors.warningSoft,
          child: Text(
            'Ngoài khu vực đã chọn: ${outside.join(', ')}',
            key: const Key('plan-outside-areas'),
            style: type.bodySmall?.copyWith(color: AppColors.ink),
          ),
        ),
      if (warnings.isNotEmpty)
        _MetaSection(
          icon: Icons.info_outline_rounded,
          title: 'Lưu ý',
          background: AppColors.warningSoft,
          accent: AppColors.warning,
          children: [
            for (final warning in warnings)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  warning,
                  style: type.bodySmall?.copyWith(color: AppColors.ink),
                ),
              ),
          ],
        ),
    ];
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _MetaNotice extends StatelessWidget {
  const _MetaNotice({
    required this.icon,
    required this.color,
    required this.background,
    required this.child,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _MetaSection extends StatelessWidget {
  const _MetaSection({
    required this.icon,
    required this.title,
    required this.children,
    this.background = AppColors.surfaceLow,
    this.accent = AppColors.primary,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;
  final Color background;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(fontSize: 12.5, color: AppColors.ink),
                ),
              ),
            ],
          ),
          ...children,
        ],
      ),
    );
  }
}
