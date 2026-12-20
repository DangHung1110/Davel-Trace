import 'package:flutter/material.dart';

import '../../../app_state.dart';
import '../../../theme/app_theme.dart';
import '../../auth/presentation/auth_page.dart' show authSea;

const travelPhotos = {
  'Biển': 'my-khe',
  'Thiên nhiên': 'son-tra',
  'Văn hóa': 'marble-mountains',
  'Phố đêm': 'dragon-bridge',
};
const travelExtras = {
  'Ẩm thực': Icons.ramen_dining_rounded,
  'Cà phê': Icons.local_cafe_outlined,
  'Bảo tàng': Icons.museum_outlined,
  'Mua sắm': Icons.shopping_bag_outlined,
};
final travelInterests = [...travelPhotos.keys, ...travelExtras.keys];

class TravelWelcome extends StatefulWidget {
  const TravelWelcome({super.key, required this.state, required this.onDone});
  final AppState state;
  final VoidCallback onDone;
  @override
  State<TravelWelcome> createState() => _TravelWelcomeState();
}

class _TravelWelcomeState extends State<TravelWelcome> {
  final _form = GlobalKey<FormState>();
  late final _profile = widget.state.activeProfile;
  late final _name = TextEditingController(text: _profile?.displayName);
  late final _choices = {...?_profile?.preferredActivities};
  late String _party = _profile?.partyType ?? 'solo';
  late int _pace = _profile?.pace ?? 2;
  late int _cost = _profile?.spendingLevel ?? 2;
  bool _details = false, _saving = false;
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _toggle(String name) => setState(() {
    if (!_choices.remove(name)) _choices.add(name);
  });
  Future<void> _continue() async {
    if (!_details) {
      setState(() => _details = true);
      return;
    }
    if (_saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final data = <String, dynamic>{
      'display_name': _name.text.trim(),
      'language': 'vi',
      'party_type': _party,
      'trip_purpose': _profile?.tripPurpose ?? 'discovery',
      'pace': _pace,
      'fitness': _profile?.fitness ?? 2,
      'spending_level': _cost,
      'preferred_activities': _choices.toList(),
      'food_preferences': _profile?.foodPreferences ?? <String>[],
      'usual_transport': _profile?.usualTransport ?? <String>[],
      'allergies': _profile?.allergies ?? <String>[],
      'must_avoid': _profile?.mustAvoid ?? <String>[],
      'accessibility_needs': _profile?.accessibilityNeeds ?? <String>[],
    };
    try {
      if (_profile == null) {
        await widget.state.createProfile(data);
      } else {
        await widget.state.updateActiveProfile(data);
      }
      if (mounted) widget.onDone();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error =
              widget.state.errorMessage ?? 'Chưa lưu được hồ sơ. Hãy thử lại.';
        });
      }
    }
  }

  Widget _photo(String label, String asset) {
    final selected = _choices.contains(label);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(18),
        color: authSea,
        child: InkWell(
          key: ValueKey('interest-$asset'),
          onTap: () => _toggle(label),
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/images/danang-$asset.jpg',
                  fit: BoxFit.cover,
                  cacheWidth: 560,
                  excludeFromSemantics: true,
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x10000000),
                        Color(0x05000000),
                        Color(0xc000191e),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: selected ? const Color(0x28006954) : null,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      width: 3,
                      color: selected
                          ? const Color(0xff8ee6c6)
                          : Colors.transparent,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.topRight,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.6),
                          color: selected ? authSea : Colors.black26,
                        ),
                        child: selected
                            ? const Icon(
                                Icons.check_rounded,
                                color: Colors.white,
                                size: 19,
                              )
                            : null,
                      ),
                    ),
                    SizedBox(
                      height: (MediaQuery.sizeOf(context).height * .09).clamp(
                        40.0,
                        78.0,
                      ),
                    ),
                    Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _options<T>(
    String label,
    Map<T, String> options,
    T value,
    ValueChanged<T> change,
  ) => Padding(
    padding: const EdgeInsets.only(top: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final item in options.entries)
              ChoiceChip(
                key: ValueKey('$label-${item.key}'),
                label: Text(item.value),
                selected: item.key == value,
                onSelected: (_) => setState(() => change(item.key)),
              ),
          ],
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return PopScope(
      canPop: !_details && !_saving,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _details && !_saving) setState(() => _details = false);
      },
      child: Scaffold(
        backgroundColor: t.paper,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 16, 0),
                    child: Row(
                      children: [
                        if (_details)
                          IconButton(
                            onPressed: _saving
                                ? null
                                : () => setState(() => _details = false),
                            tooltip: 'Quay lại',
                            icon: const Icon(Icons.arrow_back_rounded),
                          )
                        else
                          Transform.rotate(
                            angle: .65,
                            child: Icon(
                              Icons.navigation_rounded,
                              color: t.accent,
                              size: 26,
                            ),
                          ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Davel Trace',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: t.ink,
                              fontSize: 18,
                              letterSpacing: -.6,
                            ),
                          ),
                        ),
                        TextButton(
                          key: const Key('skip-preferences'),
                          onPressed: _saving ? null : widget.onDone,
                          child: const Text('Để sau'),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Row(
                      children: [
                        for (int i = 0; i < 2; i++)
                          Expanded(
                            child: Container(
                              margin: EdgeInsets.only(left: i * 6.0),
                              height: 4,
                              decoration: BoxDecoration(
                                color: _details || i == 0 ? t.accent : t.line,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      key: ValueKey(_details),
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                      children: [
                        Text(
                          _details
                              ? 'Bạn thường đi thế nào?'
                              : 'Bạn thích khám phá gì?',
                          style: TextStyle(
                            color: t.ink,
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            height: 1.22,
                            letterSpacing: -.9,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _details
                              ? 'Davel Trace sẽ dùng các lựa chọn này khi gợi ý lịch trình.'
                              : 'Chọn nhiều sở thích để gợi ý của Davel Trace hợp với bạn hơn.',
                          style: TextStyle(
                            color: t.muted,
                            fontSize: 14,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 22),
                        if (!_details) ...[
                          LayoutBuilder(
                            builder: (context, size) => Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: [
                                for (final photo in travelPhotos.entries)
                                  SizedBox(
                                    width:
                                        MediaQuery.textScalerOf(context)
                                                .scale(16) >
                                            23
                                        ? size.maxWidth
                                        : (size.maxWidth - 12) / 2,
                                    child: _photo(photo.key, photo.value),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              for (final item in travelExtras.entries)
                                FilterChip(
                                  avatar: Icon(item.value, size: 18),
                                  label: Text(item.key),
                                  selected: _choices.contains(item.key),
                                  onSelected: (_) => _toggle(item.key),
                                ),
                            ],
                          ),
                        ] else ...[
                          Form(
                            key: _form,
                            child: TextFormField(
                              key: const Key('welcome-name'),
                              controller: _name,
                              enabled: !_saving,
                              textInputAction: TextInputAction.done,
                              maxLength: 120,
                              decoration: const InputDecoration(
                                labelText: 'Tên bạn muốn được gọi',
                                hintText: 'Ví dụ: Minh An',
                                prefixIcon: Icon(Icons.person_outline_rounded),
                                counterText: '',
                              ),
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'Nhập tên hiển thị của bạn.'
                                  : null,
                            ),
                          ),
                          _options(
                            'Bạn thường đi cùng ai?',
                            const {
                              'solo': 'Một mình',
                              'couple': 'Cặp đôi',
                              'family': 'Gia đình',
                              'friends': 'Nhóm bạn',
                            },
                            _party,
                            (v) => _party = v,
                          ),
                          _options(
                            'Nhịp độ',
                            const {1: 'Thư thả', 2: 'Vừa phải', 3: 'Năng động'},
                            _pace,
                            (v) => _pace = v,
                          ),
                          _options(
                            'Mức chi tiêu',
                            const {
                              1: 'Tiết kiệm',
                              2: 'Vừa phải',
                              3: 'Thoải mái',
                            },
                            _cost,
                            (v) => _cost = v,
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_error != null)
                          Text(_error!, style: TextStyle(color: t.error)),
                        FilledButton(
                          key: const Key('welcome-next'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 54),
                            backgroundColor: t.accent,
                            foregroundColor: t.onAccent,
                            shape: const StadiumBorder(),
                          ),
                          onPressed: _saving ? null : _continue,
                          child: Text(
                            _saving
                                ? 'Đang lưu…'
                                : _details
                                ? 'Lưu hồ sơ'
                                : _choices.isEmpty
                                ? 'Tiếp tục'
                                : 'Tiếp tục · ${_choices.length} đã chọn',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
