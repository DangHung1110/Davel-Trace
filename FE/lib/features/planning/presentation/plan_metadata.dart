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
    final t = context.mvp3;
    final warnings = plan.warnings
        .where(
          (warning) =>
              outside.isEmpty ||
              (warning != 'outside_areas' &&
                  !warning.startsWith('khu vuc da chon khong co diem phu hop')),
        )
        .map(friendlyPlanWarning)
        .whereType<String>()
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

    final warnBg = t.isDark
        ? const Color(0xFF282218)
        : const Color(0xFFFAF6EC);
    final warnFg = t.isDark ? const Color(0xFFF3C669) : const Color(0xFF9A6700);

    final children = <Widget>[
      if (day != null || date != null || start != null)
        _MetaNotice(
          icon: Icons.schedule_rounded,
          color: t.accent,
          background: t.soft,
          child: Text(
            'Lập tiếp từ ${[if (day != null) 'Ngày $day', if (date != null) '${date.day}/${date.month}/${date.year}', if (start != null) '$start'].join(' · ')}',
            key: const Key('plan-window'),
            style: type.bodySmall?.copyWith(
              color: t.accent,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      if (gps.isNotEmpty)
        _MetaNotice(
          icon: gps['used'] == true
              ? Icons.my_location_rounded
              : Icons.location_off_outlined,
          color: gps['used'] == true ? t.accent : warnFg,
          background: gps['used'] == true ? t.soft : warnBg,
          child: Text(
            gps['used'] == true
                ? (anchor == null || anchor.isEmpty
                      ? 'Xuất phát từ vị trí GPS của bạn'
                      : 'Xuất phát từ vị trí GPS gần $anchor$distance')
                : 'Không dùng được vị trí GPS. Tuyến đi dùng điểm xuất phát dự phòng.',
            key: const Key('plan-gps-origin'),
            style: type.bodySmall?.copyWith(color: t.ink),
          ),
        ),
      if (plan.accessFees.isNotEmpty)
        _MetaSection(
          icon: Icons.confirmation_number_outlined,
          title: 'Phụ phí đã gồm trong tổng dự kiến',
          background: t.ground,
          accent: t.accent,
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
                    type.bodySmall?.copyWith(color: t.ink),
                  ),
                ),
              ),
          ],
        ),
      if (moves.isNotEmpty)
        _MetaSection(
          icon: Icons.directions_boat_outlined,
          title: 'Chặng chuyển tiếp',
          background: t.ground,
          accent: t.accent,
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
                  style: type.bodySmall?.copyWith(color: t.ink),
                ),
              ),
          ],
        ),
      if (outside.isNotEmpty)
        _MetaNotice(
          icon: Icons.map_outlined,
          color: warnFg,
          background: warnBg,
          child: Text(
            'Ngoài khu vực đã chọn: ${outside.join(', ')}',
            key: const Key('plan-outside-areas'),
            style: type.bodySmall?.copyWith(color: t.ink),
          ),
        ),
      if (warnings.isNotEmpty)
        _MetaSection(
          icon: Icons.info_outline_rounded,
          title: 'Lưu ý',
          background: warnBg,
          accent: warnFg,
          children: [
            for (final warning in warnings)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          color: warnFg.withValues(alpha: 0.7),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        warning,
                        style: type.bodySmall?.copyWith(
                          color: t.ink,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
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
    final t = context.mvp3;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: t.line),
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
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontSize: 12.5,
                    color: t.ink,
                  ),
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

String? friendlyPlanWarning(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final dayPrefixMatch = RegExp(
    r'^ngay\s+(\d+)\s*:\s*',
    caseSensitive: false,
  ).firstMatch(trimmed);
  final dayPrefix = dayPrefixMatch != null ? 'Ngày ${dayPrefixMatch[1]}: ' : '';
  final text = dayPrefixMatch != null
      ? trimmed.substring(dayPrefixMatch.end).trim()
      : trimmed;
  if (text.isEmpty) return null;
  final lower = text.toLowerCase();
  // Hide purely internal solver/data-pipeline/fallback notes from end users.
  if (lower.contains('snapshot') ||
      lower.contains('lane a') ||
      lower.contains('noi long bo dem') ||
      lower.contains('hard-filter') ||
      lower.contains('solution pool') ||
      lower.contains('jaccard') ||
      lower.contains('trong pool') ||
      lower.contains('khong loc theo khu vuc') ||
      lower.contains('du lieu nay chua chia khu vuc') ||
      lower.contains('plan_polish_fallback') ||
      lower.contains('khong lay duoc du bao thoi tiet') ||
      lower.contains('nhiet do gia dinh') ||
      lower.contains('mua coi nhu 0%') ||
      lower.contains('chua co du bao thoi tiet') ||
      RegExp(r'chi tra \d+ phuong an dap ung du yeu cau').hasMatch(lower) ||
      RegExp(r'^template\s+.+:\s*khong co ung vien').hasMatch(lower)) {
    return null;
  }
  final notUnderstood = RegExp(
    r"chua hieu hoat dong '([^']+)'",
    caseSensitive: false,
  ).firstMatch(text);
  if (notUnderstood != null) {
    return 'Chưa tìm được địa điểm phù hợp với "${notUnderstood[1]}" nên tạm bỏ qua.';
  }
  final droppedMust = RegExp(
    r"khong dua vao lich '([^']+)':\s*(.+)",
    caseSensitive: false,
  ).firstMatch(text);
  if (droppedMust != null) {
    final place = droppedMust[1]!;
    final reason = droppedMust[2]!.toLowerCase();
    if (reason.contains('diem chua xac minh')) {
      return 'Chưa đưa "$place" vào lịch vì địa điểm chưa được xác minh.';
    }
    if (reason.contains('khong co trong du lieu')) {
      return 'Chưa tìm thấy "$place" trong danh mục địa điểm hiện có.';
    }
    if (reason.contains('bi loai boi ho so')) {
      return 'Chưa đưa "$place" vào lịch vì xung đột với hồ sơ sức khỏe hoặc sở thích.';
    }
    if (reason.contains('khong hop template')) {
      return 'Chưa đưa "$place" vào lịch vì chưa phù hợp với phong cách chuyến đi.';
    }
    if (reason.contains('nghi vao')) {
      return 'Chưa đưa "$place" vào lịch vì địa điểm đóng cửa vào ngày đi.';
    }
    return 'Chưa đưa "$place" vào lịch vì chưa khớp khung giờ hoặc phương tiện.';
  }
  final keptOverride = RegExp(
    r"giu '([^']+)' theo yeu cau",
    caseSensitive: false,
  ).firstMatch(text);
  if (keptOverride != null) {
    return 'Đã giữ "${keptOverride[1]}" trong lịch theo lựa chọn ưu tiên của bạn.';
  }
  final mergedPoi = RegExp(
    r"'([^']+)' da gop vao '([^']+)'",
    caseSensitive: false,
  ).firstMatch(text);
  if (mergedPoi != null) {
    return '"${mergedPoi[1]}" đã được gộp vào địa điểm "${mergedPoi[2]}".';
  }
  final outsideWindow = RegExp(
    r"'([^']+)' chi co y nghia trong khung",
    caseSensitive: false,
  ).firstMatch(text);
  if (outsideWindow != null) {
    return 'Hoạt động "${outsideWindow[1]}" nằm ngoài khung giờ của chuyến đi.';
  }
  final overBudget = RegExp(
    r"ngan sach khong du cho hoat dong '([^']+)'",
    caseSensitive: false,
  ).firstMatch(text);
  if (overBudget != null) {
    return 'Ngân sách hiện tại chưa đủ cho hoạt động "${overBudget[1]}".';
  }
  final noVerifiedAct = RegExp(
    r"chua co diem da xac minh phu hop voi hoat dong '([^']+)'",
    caseSensitive: false,
  ).firstMatch(text);
  if (noVerifiedAct != null) {
    return 'Chưa có địa điểm phù hợp cho "${noVerifiedAct[1]}" trong khung giờ này.';
  }
  final blockedAct = RegExp(
    r"ho so nay khong xep hoat dong '([^']+)'",
    caseSensitive: false,
  ).firstMatch(text);
  if (blockedAct != null) {
    return 'Hoạt động "${blockedAct[1]}" chưa phù hợp với hồ sơ sức khỏe hoặc sở thích của bạn.';
  }
  if (lower.startsWith('phuong an chua dap ung diem bat buoc:')) {
    final rest = text.substring(text.indexOf(':') + 1).trim();
    return 'Chưa kịp xếp điểm bắt buộc: $rest';
  }
  if (text == 'outside_areas' ||
      lower.startsWith('khu vuc da chon khong co diem phu hop')) {
    return 'Một số mong muốn nằm ngoài khu vực đã chọn.';
  }
  if (lower.contains('chi phi la uoc tinh') ||
      lower.contains('uoc tinh') && lower.contains('ve')) {
    return 'Chi phí trong lịch là mức ước tính, có thể thay đổi thực tế.';
  }
  if (lower.contains('gio mo cua chua xac minh') ||
      lower.contains('chua xac minh gio')) {
    return 'Một vài địa điểm chưa có giờ mở cửa chính thức; bạn nên kiểm tra lại trước khi đi.';
  }
  if (lower.contains('du bao mua')) {
    return 'Có khả năng có mưa; lịch đã ưu tiên thêm điểm trong nhà phù hợp.';
  }
  if (lower.contains('chua co du bao thoi tiet')) {
    return '${dayPrefix}Ngày đi nằm ngoài khoảng dự báo thời tiết 7 ngày; lịch tạm tính theo thời tiết nắng ráo.';
  }
  final lunchOnSite = RegExp(
    r'bua trua an tai (.+?) \(diem di ca ngay\)',
    caseSensitive: false,
  ).firstMatch(text);
  if (lunchOnSite != null) {
    return '${dayPrefix}Bữa trưa dùng ngay tại ${lunchOnSite[1]} nên không xếp thêm nhà hàng riêng.';
  }
  final shrunkRest = RegExp(
    r'nghi trua .*?rut ngan con (\d+) phut',
    caseSensitive: false,
  ).firstMatch(lower);
  if (shrunkRest != null) {
    return '${dayPrefix}Thời gian nghỉ trưa được rút ngắn còn ${shrunkRest[1]} phút để vừa lịch trình.';
  }
  final partialDays = RegExp(
    r'chi xep duoc (\d+)/(\d+) ngay',
    caseSensitive: false,
  ).firstMatch(lower);
  if (partialDays != null) {
    return 'Chỉ xếp được ${partialDays[1]}/${partialDays[2]} ngày với điều kiện hiện tại.';
  }
  if (lower.startsWith('khong tim duoc lich')) {
    return 'Chưa tìm được lịch phù hợp với toàn bộ điều kiện hiện tại; bạn có thể thử nới nhẹ ngân sách hoặc khung giờ.';
  }
  if (lower.contains('khong dung diem xuat phat') ||
      lower.contains('gps')) {
    return 'Không dùng được vị trí hiện tại; lộ trình dùng điểm xuất phát dự phòng.';
  }
  if (lower.contains('must_visit') || lower.contains('khong xep duoc')) {
    return 'Một số điểm yêu cầu chưa xếp vừa khung giờ chuyến đi.';
  }
  final closedOnDay = RegExp(
    r'^(.+?)\s+nghi vao\s+(chu nhat|thu\s+\d+)',
    caseSensitive: false,
  ).firstMatch(text);
  if (closedOnDay != null) {
    final place = closedOnDay[1]!.trim();
    final rawDow = closedOnDay[2]!.toLowerCase().trim();
    final dow = rawDow == 'chu nhat'
        ? 'Chủ nhật'
        : rawDow.replaceFirst('thu', 'Thứ');
    return '$dayPrefix$place thường nghỉ vào $dow — nên kiểm tra trước khi đi.';
  }
  final seasonalTransfer = RegExp(
    r'^(.+?):\s*(.+?)\s+chi chay deu\s+(.+?)\s*\(',
    caseSensitive: false,
  ).firstMatch(text);
  if (seasonalTransfer != null) {
    return '$dayPrefix${seasonalTransfer[1]}: ${seasonalTransfer[2]} thường hoạt động ổn định vào ${seasonalTransfer[3]} — nên kiểm tra thời tiết trước khi đi.';
  }
  return '$dayPrefix$text';
}
