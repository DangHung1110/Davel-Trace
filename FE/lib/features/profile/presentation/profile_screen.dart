import 'package:flutter/material.dart';

import '../../../app_state.dart';
import 'travel_welcome.dart';
import '../../../shared/widgets/app_alerts.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';

const _paceLabels = ['Thư thả', 'Vừa phải', 'Năng động'];
const _fitnessLabels = ['Đi nhẹ nhàng', 'Đi bộ vừa phải', 'Đi bộ nhiều'];
const _spendingLabels = ['Tiết kiệm', 'Vừa phải', 'Thoải mái'];

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.state,
    this.onReady,
    this.showHeader = true,
  });

  final AppState state;
  final VoidCallback? onReady;
  final bool showHeader;

  Future<void> _openEditor(BuildContext context, {UserProfile? profile}) async {
    final data = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => ProfileEditor(profile: profile),
    );
    if (data == null || !context.mounted) return;
    try {
      if (profile == null) {
        await state.createProfile(data);
        if (context.mounted) {
          showAppSuccess(context, 'Đã tạo hồ sơ du lịch.');
        }
      } else {
        await state.updateActiveProfile(data);
        if (context.mounted) {
          showAppSuccess(context, 'Đã lưu sở thích du lịch.');
        }
      }
      onReady?.call();
    } catch (_) {
      if (context.mounted) _showError(context, state.errorMessage);
    }
  }

  Future<void> _resetPreferences(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          state.isDemoManagement
              ? 'Đặt lại lịch mẫu?'
              : 'Đặt lại sở thích mặc định?',
        ),
        content: Text(
          state.isDemoManagement
              ? 'Các phương án gợi ý mẫu sẽ được đưa về trạng thái ban đầu.'
              : 'Các sở thích ăn uống, hoạt động và nhịp đi hiện tại sẽ quay về mặc định.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Đặt lại'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      if (state.isDemoManagement) {
        state.resetDemoPlanning();
        if (context.mounted) showAppSuccess(context, 'Đã đặt lại lịch mẫu.');
      } else {
        await state.resetActiveProfile();
        if (context.mounted) {
          showAppSuccess(context, 'Đã đặt lại sở thích về mặc định.');
        }
      }
    } catch (_) {
      if (context.mounted) _showError(context, state.errorMessage);
    }
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xóa hồ sơ?'),
        content: const Text(
          'Các chuyến đi và khoản chi thuộc hồ sơ này cũng sẽ bị xóa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await state.deleteActiveProfile();
      if (context.mounted) showAppSuccess(context, 'Đã xóa hồ sơ.');
    } catch (_) {
      if (context.mounted) _showError(context, state.errorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final profile = state.activeProfile;
    if (profile == null) {
      return ProfileOnboarding(
        busy: state.isMutating,
        errorMessage: state.errorMessage,
        onSubmit: (data) async {
          await state.createProfile(data);
          onReady?.call();
        },
      );
    }
    return ColoredBox(
      color: t.ground,
      child: Column(
        children: [
          if (showHeader)
            AppHeader(
              compact: true,
              section: 'Sở thích du lịch',
              trailing: state.isDemoManagement
                  ? IconButton(
                      tooltip: 'Thêm hồ sơ',
                      onPressed: state.isMutating
                          ? null
                          : () => _openEditor(context),
                      icon: const Icon(Icons.person_add_alt_1_outlined),
                    )
                  : null,
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                Text(
                  state.isDemoManagement
                      ? 'Sở thích trong chuyến đi mẫu.'
                      : 'Sở thích này dùng cho các chuyến đi mới.',
                  style: TextStyle(color: t.muted),
                ),
                const SizedBox(height: 18),
                if (state.profiles.length > 1) ...[
                  DropdownButtonFormField<String>(
                    style: Theme.of(context).textTheme.bodyLarge,
                    isExpanded: true,
                    key: const Key('profile-switcher'),
                    initialValue: profile.id,
                    decoration: const InputDecoration(
                      labelText: 'Hồ sơ đang dùng',
                    ),
                    items: state.profiles
                        .map(
                          (item) => DropdownMenuItem(
                            value: item.id,
                            child: Text(item.displayName),
                          ),
                        )
                        .toList(),
                    onChanged: state.isMutating
                        ? null
                        : (id) async {
                            if (id == null) return;
                            try {
                              await state.selectProfile(
                                state.profiles.firstWhere(
                                  (item) => item.id == id,
                                ),
                              );
                            } catch (_) {
                              if (context.mounted) {
                                _showError(context, state.errorMessage);
                              }
                            }
                          },
                  ),
                  const SizedBox(height: 14),
                ],
                SurfaceCard(
                  elevated: true,
                  radius: 20,
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      AvatarInitials(label: profile.displayName, size: 62),
                      const SizedBox(height: 12),
                      Text(
                        profile.displayName,
                        style: Theme.of(context).textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        alignment: WrapAlignment.center,
                        children: [
                          StatusPill(
                            icon: Icons.people_outline_rounded,
                            label: _party(profile.partyType),
                            background: t.soft,
                            foreground: t.accent,
                          ),
                          StatusPill(
                            icon: Icons.explore_outlined,
                            label: _purpose(profile.tripPurpose),
                            background: t.toneAt(1).background,
                            foreground: t.toneAt(1).foreground,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Divider(height: 1),
                      const SizedBox(height: 6),
                      _ProfileRow(
                        label: 'Kiểu nhóm',
                        value: _party(profile.partyType),
                      ),
                      _ProfileRow(
                        label: 'Mục đích',
                        value: _purpose(profile.tripPurpose),
                      ),
                      _ProfileRow(
                        label: 'Nhịp đi',
                        value: _paceLabels[profile.pace.clamp(1, 3) - 1],
                      ),
                      _ProfileRow(
                        label: 'Thể lực',
                        value: _fitnessLabels[profile.fitness.clamp(1, 3) - 1],
                      ),
                      _ProfileRow(
                        label: 'Mức chi',
                        value:
                            _spendingLabels[profile.spendingLevel.clamp(1, 3) -
                                1],
                      ),
                      _ProfileRow(
                        label: 'Hoạt động',
                        value: profile.preferredActivities.isEmpty
                            ? 'Chưa đặt'
                            : profile.preferredActivities.join(', '),
                      ),
                      _ProfileRow(
                        label: 'Phương tiện',
                        value: profile.usualTransport.isEmpty
                            ? 'Chưa đặt'
                            : profile.usualTransport.join(', '),
                      ),
                      _ProfileRow(
                        label: 'Ẩm thực',
                        value: profile.foodPreferences.isEmpty
                            ? 'Chưa đặt'
                            : profile.foodPreferences.join(', '),
                      ),
                      _ProfileRow(
                        label: 'Cần tránh',
                        value: profile.mustAvoid.isEmpty
                            ? 'Không có'
                            : profile.mustAvoid.join(', '),
                      ),
                      _ProfileRow(
                        label: 'Dị ứng',
                        value: profile.allergies.isEmpty
                            ? 'Không có'
                            : profile.allergies.join(', '),
                      ),
                      _ProfileRow(
                        label: 'Hỗ trợ',
                        value: profile.accessibilityNeeds.isEmpty
                            ? 'Không có'
                            : profile.accessibilityNeeds.join(', '),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const Key('edit-profile-button'),
                  onPressed: state.isMutating
                      ? null
                      : () => _openEditor(context, profile: profile),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Chỉnh sở thích du lịch'),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  key: const Key('offline-reset-action'),
                  onPressed: state.isMutating
                      ? null
                      : () => _resetPreferences(context),
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: Text(
                    state.isDemoManagement
                        ? 'Đặt lại lịch mẫu'
                        : 'Đặt lại sở thích mặc định',
                  ),
                ),
                const SizedBox(height: 8),
                if (state.isDemoManagement)
                  TextButton.icon(
                    onPressed: state.isMutating ? null : () => _delete(context),
                    icon: Icon(
                      Icons.delete_outline,
                      color: t.error,
                    ),
                    label: Text(
                      'Xóa hồ sơ',
                      style: TextStyle(color: t.error),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileOnboarding extends StatefulWidget {
  const ProfileOnboarding({
    super.key,
    required this.onSubmit,
    required this.busy,
    this.errorMessage,
  });
  final Future<void> Function(Map<String, dynamic>) onSubmit;
  final bool busy;
  final String? errorMessage;

  @override
  State<ProfileOnboarding> createState() => _ProfileOnboardingState();
}

class _ProfileOnboardingState extends State<ProfileOnboarding> {
  final _editor = GlobalKey<ProfileEditorState>();
  String? _submitError;

  @override
  Widget build(BuildContext context) {
    final err = _submitError ?? widget.errorMessage;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Tạo hồ sơ du lịch',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'Cho Davel Trace biết nên gọi bạn là gì. Bạn có thể thêm sở thích bất cứ lúc nào.',
        ),
        const SizedBox(height: 24),
        ProfileEditor(key: _editor, inline: true),
        if (err != null) ...[
          const SizedBox(height: 12),
          AppInlineAlert(
            message: err,
            onDismiss: () => setState(() => _submitError = null),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('create-first-profile-button'),
          onPressed: widget.busy
              ? null
              : () async {
                  final data = _editor.currentState?.submit();
                  if (data == null) return;
                  setState(() => _submitError = null);
                  try {
                    await widget.onSubmit(data);
                  } catch (_) {
                    if (mounted) {
                      final message =
                          widget.errorMessage ??
                          'Không thể lưu hồ sơ lúc này. Hãy thử lại.';
                      setState(() => _submitError = message);
                      if (context.mounted) showAppError(context, message);
                    }
                  }
                },
          child: Text(widget.busy ? 'Đang lưu…' : 'Lưu hồ sơ'),
        ),
      ],
    );
  }
}

class ProfileEditor extends StatefulWidget {
  const ProfileEditor({super.key, this.profile, this.inline = false});

  final UserProfile? profile;
  final bool inline;

  @override
  State<ProfileEditor> createState() => ProfileEditorState();
}

class ProfileEditorState extends State<ProfileEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _food;
  late final TextEditingController _activities;
  late final TextEditingController _transport;
  late final TextEditingController _avoid;
  late final TextEditingController _allergies;
  late final TextEditingController _accessibility;
  late String _party;
  late String _purpose;
  late double _pace;
  late double _fitness;
  late double _spending;

  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    _name = TextEditingController(text: profile?.displayName ?? '');
    _food = TextEditingController(
      text: profile?.foodPreferences.join(', ') ?? '',
    );
    _activities = TextEditingController(
      text: profile?.preferredActivities.join(', ') ?? '',
    );
    _transport = TextEditingController(
      text: profile?.usualTransport.join(', ') ?? '',
    );
    _avoid = TextEditingController(text: profile?.mustAvoid.join(', ') ?? '');
    _allergies = TextEditingController(
      text: profile?.allergies.join(', ') ?? '',
    );
    _accessibility = TextEditingController(
      text: profile?.accessibilityNeeds.join(', ') ?? '',
    );
    _party = profile?.partyType ?? 'solo';
    _purpose = profile?.tripPurpose ?? 'leisure';
    _pace = (profile?.pace ?? 2).toDouble();
    _fitness = (profile?.fitness ?? 2).toDouble();
    _spending = (profile?.spendingLevel ?? 2).toDouble();
  }

  @override
  void dispose() {
    _name.dispose();
    _food.dispose();
    _activities.dispose();
    _transport.dispose();
    _avoid.dispose();
    _allergies.dispose();
    _accessibility.dispose();
    super.dispose();
  }

  Map<String, dynamic>? submit() {
    if (!_formKey.currentState!.validate()) return null;
    return {
      'display_name': _name.text.trim(),
      'language': 'vi',
      'party_type': _party,
      'trip_purpose': _purpose,
      'spending_level': _spending.round(),
      'pace': _pace.round(),
      'fitness': _fitness.round(),
      'food_preferences': _food.text
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList(),
      'preferred_activities': _csv(_activities.text),
      'usual_transport': _csv(_transport.text),
      'must_avoid': _csv(_avoid.text),
      'allergies': _csv(_allergies.text),
      'accessibility_needs': _csv(_accessibility.text),
    };
  }

  InputDecoration _fieldDecoration(Mvp3Tokens t, {String? hintText}) =>
      InputDecoration(
        hintText: hintText,
        isDense: true,
        filled: true,
        fillColor: t.ground,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        hintStyle: TextStyle(color: t.muted, fontSize: 13.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: t.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: t.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: t.accent, width: 1.6),
        ),
      );

  Widget _labeledField(Mvp3Tokens t, String label, Widget field) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        style: TextStyle(
          color: t.ink,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 6),
      field,
    ],
  );

  Widget _sliderRow(
    Mvp3Tokens t, {
    Key? sliderKey,
    required String title,
    required String valueLabel,
    required double value,
    required List<String> labels,
    required ValueChanged<double> onChanged,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: t.ink,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: t.soft,
              borderRadius: BorderRadius.circular(Mvp3Radii.full),
            ),
            child: Text(
              valueLabel,
              style: TextStyle(
                color: t.accent,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 4,
          activeTrackColor: t.accent,
          inactiveTrackColor: t.line,
          thumbColor: t.accent,
          overlayColor: t.accent.withValues(alpha: 0.14),
        ),
        child: Slider(
          key: sliderKey,
          value: value,
          min: 1,
          max: 3,
          divisions: 2,
          semanticFormatterCallback: (v) => labels[v.round() - 1],
          onChanged: onChanged,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final form = Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.inline) ...[
            Text(
              widget.profile == null
                  ? 'Tạo hồ sơ du lịch'
                  : 'Chỉnh sở thích du lịch',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 14),
          ],
          _labeledField(
            t,
            'Tên bạn muốn được gọi',
            TextFormField(
              key: const Key('profile-name-field'),
              controller: _name,
              maxLength: 120,
              style: TextStyle(color: t.ink, fontSize: 14.5),
              decoration: _fieldDecoration(
                t,
                hintText: 'Ví dụ: Minh An',
              ).copyWith(counterText: ''),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Nhập tên hiển thị'
                  : null,
            ),
          ),
          const SizedBox(height: 10),
          ExpansionTile(
            key: const Key('profile-more-options'),
            maintainState: true,
            initiallyExpanded: widget.profile != null,
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(top: 6, bottom: 8),
            shape: const Border(),
            collapsedShape: const Border(),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: Text(
              widget.profile == null
                  ? 'Thêm sở thích (tùy chọn)'
                  : 'Sở thích và nhu cầu',
              style: TextStyle(
                color: t.ink,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            children: [
              _labeledField(
                t,
                'Bạn thường đi',
                DropdownButtonFormField<String>(
                  style: Theme.of(context).textTheme.bodyLarge,
                  isExpanded: true,
                  initialValue: _party,
                  dropdownColor: t.paper,
                  decoration: _fieldDecoration(t),
                  items: const [
                    DropdownMenuItem(value: 'solo', child: Text('Một mình')),
                    DropdownMenuItem(value: 'couple', child: Text('Cặp đôi')),
                    DropdownMenuItem(value: 'family', child: Text('Gia đình')),
                    DropdownMenuItem(value: 'friends', child: Text('Nhóm bạn')),
                  ],
                  onChanged: (value) => setState(() => _party = value!),
                ),
              ),
              const SizedBox(height: 12),
              _labeledField(
                t,
                'Mục đích chính',
                DropdownButtonFormField<String>(
                  style: Theme.of(context).textTheme.bodyLarge,
                  isExpanded: true,
                  initialValue: _purpose,
                  dropdownColor: t.paper,
                  decoration: _fieldDecoration(t),
                  items: const [
                    DropdownMenuItem(
                      value: 'leisure',
                      child: Text('Nghỉ dưỡng'),
                    ),
                    DropdownMenuItem(
                      value: 'discovery',
                      child: Text('Khám phá'),
                    ),
                    DropdownMenuItem(value: 'food', child: Text('Ẩm thực')),
                    DropdownMenuItem(
                      value: 'business',
                      child: Text('Công tác'),
                    ),
                  ],
                  onChanged: (value) => setState(() => _purpose = value!),
                ),
              ),
              const SizedBox(height: 12),
              _labeledField(
                t,
                'Món yêu thích',
                TextFormField(
                  controller: _food,
                  style: TextStyle(color: t.ink, fontSize: 14.5),
                  decoration: _fieldDecoration(
                    t,
                    hintText: 'mì Quảng, hải sản',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _labeledField(
                t,
                'Hoạt động yêu thích',
                TextFormField(
                  controller: _activities,
                  style: TextStyle(color: t.ink, fontSize: 14.5),
                  decoration: _fieldDecoration(
                    t,
                    hintText: 'biển, bảo tàng, ẩm thực',
                  ),
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _activities,
                builder: (context, value, _) {
                  final values = _csv(value.text).toList();
                  return Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final tag in travelInterests)
                        FilterChip(
                          label: Text(tag),
                          selected: values.any(
                            (v) => v.toLowerCase() == tag.toLowerCase(),
                          ),
                          onSelected: (on) {
                            final next = values
                                .where(
                                  (v) => v.toLowerCase() != tag.toLowerCase(),
                                )
                                .toList();
                            if (on) next.add(tag);
                            _activities.text = next.join(', ');
                          },
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              _labeledField(
                t,
                'Phương tiện thường dùng',
                TextFormField(
                  controller: _transport,
                  style: TextStyle(color: t.ink, fontSize: 14.5),
                  decoration: _fieldDecoration(
                    t,
                    hintText: 'xe máy, taxi, đi bộ',
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Điều cần lưu ý khi đi',
                style: TextStyle(
                  color: t.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              _labeledField(
                t,
                'Những điều cần tránh',
                TextFormField(
                  controller: _avoid,
                  style: TextStyle(color: t.ink, fontSize: 14.5),
                  decoration: _fieldDecoration(t, hintText: 'bar ồn, leo dốc'),
                ),
              ),
              const SizedBox(height: 12),
              _labeledField(
                t,
                'Dị ứng',
                TextFormField(
                  controller: _allergies,
                  style: TextStyle(color: t.ink, fontSize: 14.5),
                  decoration: _fieldDecoration(
                    t,
                    hintText: 'hải sản, đậu phộng',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _labeledField(
                t,
                'Nhu cầu hỗ trợ tiếp cận',
                TextFormField(
                  controller: _accessibility,
                  style: TextStyle(color: t.ink, fontSize: 14.5),
                  decoration: _fieldDecoration(
                    t,
                    hintText: 'lối đi xe lăn, ít cầu thang',
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                decoration: BoxDecoration(
                  color: t.ground,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: t.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sliderRow(
                      t,
                      title: 'Nhịp đi',
                      valueLabel: _paceLabels[_pace.round() - 1],
                      value: _pace,
                      labels: _paceLabels,
                      onChanged: (value) => setState(() => _pace = value),
                    ),
                    _sliderRow(
                      t,
                      sliderKey: const Key('profile-fitness-slider'),
                      title: 'Thể lực',
                      valueLabel: _fitnessLabels[_fitness.round() - 1],
                      value: _fitness,
                      labels: _fitnessLabels,
                      onChanged: (value) => setState(() => _fitness = value),
                    ),
                    _sliderRow(
                      t,
                      title: 'Mức chi',
                      valueLabel: _spendingLabels[_spending.round() - 1],
                      value: _spending,
                      labels: _spendingLabels,
                      onChanged: (value) => setState(() => _spending = value),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (widget.inline) {
      return form;
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Center(
        widthFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                form,
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const Key('save-profile-button'),
                    onPressed: () {
                      final data = submit();
                      if (data != null) Navigator.pop(context, data);
                    },
                    child: Text(
                      widget.profile == null ? 'Lưu hồ sơ' : 'Lưu sở thích',
                    ),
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

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: TextStyle(color: t.muted, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(color: t.ink, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

String _party(String value) => switch (value) {
  'couple' => 'Cặp đôi',
  'family' => 'Gia đình',
  'friends' => 'Nhóm bạn',
  _ => 'Một mình',
};

String _purpose(String value) => switch (value) {
  'discovery' => 'Khám phá',
  'food' => 'Ẩm thực',
  'business' => 'Công tác',
  _ => 'Nghỉ dưỡng',
};

List<String> _csv(String value) => value
    .split(',')
    .map((item) => item.trim())
    .where((item) => item.isNotEmpty)
    .toList();

void _showError(BuildContext context, String? message) {
  showAppError(context, message ?? 'Không thể hoàn tất thao tác.');
}
