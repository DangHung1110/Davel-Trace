import 'package:flutter/material.dart';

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
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'Lập tiếp từ ${[if (day != null) 'Ngày $day', if (date != null) '${date.day}/${date.month}/${date.year}', if (start != null) '$start'].join(' · ')}',
            key: const Key('plan-window'),
            style: type.bodyMedium,
          ),
        ),
      if (gps.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            gps['used'] == true
                ? (anchor == null || anchor.isEmpty
                      ? 'Xuất phát từ vị trí GPS của bạn'
                      : 'Xuất phát từ vị trí GPS gần $anchor$distance')
                : 'Không dùng được vị trí GPS. Tuyến đi dùng điểm xuất phát dự phòng.',
            key: const Key('plan-gps-origin'),
          ),
        ),
      if (plan.accessFees.isNotEmpty) ...[
        Text('Phụ phí đã gồm trong tổng dự kiến', style: type.titleSmall),
        for (final fee in plan.accessFees)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4),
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
            ),
          ),
      ],
      if (moves.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('Chặng chuyển tiếp', style: type.titleSmall),
        for (final move in moves.values)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              [
                [
                  move['mode'] == 'boat' ? 'Cano' : 'Cáp treo',
                  if (move['name'] case final String name when name.isNotEmpty)
                    name,
                  if (move['minutes'] case final num value)
                    '${value.toInt()} phút',
                ].join(' · '),
                if (move['runs'] case final String hours when hours.isNotEmpty)
                  'Giờ hoạt động $hours',
                if (move['go'] case final String go when go.isNotEmpty)
                  'Lượt đi $go',
                if (move['back'] case final String back when back.isNotEmpty)
                  'Lượt về $back',
              ].join('\n'),
            ),
          ),
      ],
      if (outside.isNotEmpty)
        Text(
          'Ngoài khu vực đã chọn: ${outside.join(', ')}',
          key: const Key('plan-outside-areas'),
        ),
      if (warnings.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('Lưu ý', style: type.titleSmall),
        for (final warning in warnings)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(warning, style: type.bodyMedium),
          ),
      ],
    ];
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}
