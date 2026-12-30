import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/errors/api_exception.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';
import '../data/group_repository.dart';

String groupError(Object error) => switch (error) {
  ApiException(statusCode: 404) => 'Chuyến đi hoặc mục này không còn khả dụng.',
  ApiException(statusCode: 403, :final message) =>
    message.trim().isEmpty
        ? 'Bạn không có quyền thực hiện thao tác này.'
        : message,
  ApiException(statusCode: 422, :final message) => _validationError(message),
  ApiException(statusCode: 500, :final message) =>
    message.trim().isEmpty || message.trim().toLowerCase() == 'loi noi bo'
        ? 'Hệ thống gặp sự cố. Hãy thử lại sau.'
        : message,
  ApiException(:final message) => message,
  _ => 'Không thể kết nối. Hãy thử lại.',
};

String _validationError(String message) {
  final trimmed = message.trim();
  if (trimmed.isEmpty ||
      trimmed.toLowerCase().startsWith('du lieu khong hop le')) {
    return 'Kiểm tra lại thông tin rồi thử lại.';
  }
  return trimmed;
}

String groupDate(String value) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return value;
  final date = value.contains('T')
      ? parsed.toUtc().add(const Duration(hours: 7))
      : parsed;
  return '${date.day}/${date.month}/${date.year}';
}

String groupDateRange(Json item) {
  final first = groupDate(textField(item, 'start_date'));
  final last = groupDate(textField(item, 'end_date'));
  return first == last || last.isEmpty ? first : '$first – $last';
}

String groupClock(String value) {
  final match = RegExp(r'(\d{2}:\d{2})').firstMatch(value);
  return match?.group(0) ?? value;
}

String groupRole(Json item) => switch (item['role']) {
  'leader' || 'owner' => 'Nhóm trưởng',
  'guest' => 'Khách đi cùng',
  _ => item['is_guest'] == true ? 'Khách đi cùng' : 'Thành viên',
};

List<String> groupInitials(GroupState group) => [
  for (final member in group.members)
    if (textField(member, 'display_name').trim().isNotEmpty)
      textField(
        member,
        'display_name',
      ).trim().split(RegExp(r'\s+')).last.characters.first.toUpperCase(),
];

double voteShare(Json round, Json plan) {
  final total = jsonObjects(round['alternatives'])
      .fold<int>(0, (sum, p) => sum + integerField(p, 'vote_count'));
  return total == 0 ? 0 : integerField(plan, 'vote_count') / total;
}

class GroupState extends ChangeNotifier {
  GroupState(this.repository, this.tripId, [Json? initial]) : detail = initial;

  final GroupRepository repository;
  final String tripId;
  Json? detail;
  String? failure;
  bool _loading = false;
  bool _disposed = false;
  int _revision = 0;

  List<Json> get allMembers => jsonObjects(detail?['members']);
  List<Json> get members =>
      allMembers.where((person) => person['active'] != false).toList();
  String get memberId => detail?['member_id']?.toString() ?? '';
  bool get isLeader => const {'owner', 'leader'}.contains(detail?['role']);
  bool get canEdit => detail != null && detail?['read_only'] != true;

  bool canEditExpense(Json entry) =>
      canEdit &&
      (entry['author_id'] == memberId ||
          isLeader &&
              !members.any((person) => person['id'] == entry['author_id']));

  String name(String id) =>
      allMembers
          .where((person) => person['id'] == id)
          .map((person) => textField(person, 'display_name'))
          .firstOrNull ??
      'Thành viên';

  Future<void> refresh() async {
    if (_loading || _disposed) return;
    _loading = true;
    final revision = _revision;
    try {
      final result = await repository.get(tripId);
      if (!_disposed && revision == _revision) {
        detail = result;
        failure = null;
      }
    } catch (error) {
      if (!_disposed && revision == _revision) {
        // If membership is revoked, remove previously shown private trip data.
        if (error is ApiException &&
            {401, 403, 404}.contains(error.statusCode)) {
          detail = null;
        }
        failure = groupError(error);
      }
    } finally {
      _loading = false;
      if (!_disposed && revision == _revision) notifyListeners();
    }
  }

  void update(Json response) {
    if (_disposed || response['trip_id'] == null) return;
    _revision++;
    detail = response;
    failure = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class GroupPolling extends StatefulWidget {
  const GroupPolling({
    super.key,
    required this.onRefresh,
    this.hasFailure,
    this.interval = const Duration(seconds: 5),
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final bool Function()? hasFailure;
  final Duration interval;
  final Widget child;

  @override
  State<GroupPolling> createState() => _GroupPollingState();
}

class _GroupPollingState extends State<GroupPolling>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _refreshing = false;
  bool _foreground = true;
  int _failures = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void didUpdateWidget(covariant GroupPolling oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.interval != widget.interval) {
      _timer?.cancel();
      _timer = null;
      _start();
    }
  }

  void _start() {
    if (_timer != null || !_foreground || !mounted) return;
    _timer = Timer(
      Duration(seconds: widget.interval.inSeconds * (1 << _failures)),
      () async {
        _timer = null;
        await _refresh();
        _start();
      },
    );
  }

  Future<void> _refresh() async {
    if (!mounted ||
        !_foreground ||
        _refreshing ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    _refreshing = true;
    try {
      await widget.onRefresh();
      _failures = (widget.hasFailure?.call() ?? false)
          ? (_failures + 1).clamp(0, 3)
          : 0;
    } catch (_) {
      _failures = (_failures + 1).clamp(0, 3);
    } finally {
      _refreshing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      _failures = 0;
      unawaited(_refresh().whenComplete(_start));
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class GroupProblem extends StatelessWidget {
  const GroupProblem({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 8),
        decoration: BoxDecoration(
          color: t.errorSoft,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: t.error.withValues(alpha: 0.28)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.error_outline_rounded,
                color: t.error,
                size: 19,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message,
                    style: TextStyle(color: t.ink, fontSize: 13.5, height: 1.4),
                  ),
                  TextButton(
                    onPressed: onRetry,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(44, 36),
                    ),
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GroupStatus extends StatelessWidget {
  const GroupStatus({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, color: context.mvp3.accent, size: 19),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: context.mvp3.muted),
        ),
      ),
    ],
  );
}

class GroupActions extends StatelessWidget {
  const GroupActions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => StickyBottomBar(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: children,
    ),
  );
}

Future<bool> confirmGroupAction(
  BuildContext context, {
  required String title,
  required String description,
  required String action,
  bool destructive = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: AppColors.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

class GroupPlacePicker extends StatefulWidget {
  const GroupPlacePicker({
    this.showAll = false,
    super.key,
    required this.repository,
    this.title = 'Chọn địa điểm',
  });

  final GroupRepository repository;
  final bool showAll;
  final String title;

  @override
  State<GroupPlacePicker> createState() => _GroupPlacePickerState();
}

class _GroupPlacePickerState extends State<GroupPlacePicker> {
  final _query = TextEditingController();
  Timer? _debounce;
  int _searchGeneration = 0;
  List<PoiItem>? _items;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.showAll) {
      unawaited(_runSearch('', dismissKeyboard: false));
    }
  }

  Future<List<PoiItem>> _fetch(String query) async {
    final items = await widget.repository.places(query);
    if (widget.showAll) return items;
    final verified = items.where((place) => place.verified).toList();
    return verified.isNotEmpty ? verified : items;
  }

  Future<void> _runSearch(
    String rawQuery, {
    required bool dismissKeyboard,
  }) async {
    final query = rawQuery.trim();
    if (query.isEmpty && !widget.showAll) {
      if (mounted) {
        setState(() {
          _items = null;
          _loading = false;
          _error = null;
        });
      }
      return;
    }
    if (dismissKeyboard) FocusScope.of(context).unfocus();
    final generation = ++_searchGeneration;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await _fetch(query);
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _items = result;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _loading = false;
        _error = 'Chưa tải được địa điểm.';
      });
    }
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty && !widget.showAll) {
      _searchGeneration++;
      setState(() {
        _items = null;
        _loading = false;
        _error = null;
      });
      return;
    }
    if (mounted) setState(() {});
    _debounce = Timer(
      const Duration(milliseconds: 260),
      () => unawaited(_runSearch(trimmed, dismissKeyboard: false)),
    );
  }

  void _searchNow() {
    _debounce?.cancel();
    unawaited(_runSearch(_query.text, dismissKeyboard: true));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: SafeArea(
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            child: TextField(
              key: const Key('group-place-search'),
              controller: _query,
              maxLength: 120,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _onQueryChanged,
              onSubmitted: (_) => _searchNow(),
              decoration: InputDecoration(
                labelText: 'Tên địa điểm',
                hintText: 'Nhập tên địa điểm (ví dụ: Cầu Rồng, Mỹ Khê)…',
                counterText: '',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.text.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          _query.clear();
                          _onQueryChanged('');
                        },
                        tooltip: 'Xóa từ khóa',
                        icon: const Icon(Icons.close_rounded),
                      )
                    : IconButton(
                        onPressed: _searchNow,
                        tooltip: 'Tìm địa điểm',
                        icon: const Icon(Icons.search),
                      ),
              ),
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (_error case final err?)
            Padding(
              padding: const EdgeInsets.all(16),
              child: GroupProblem(message: err, onRetry: _searchNow),
            )
          else if (_items == null && !_loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Gõ tên địa điểm ở Đà Nẵng — gợi ý sẽ tự động hiện ngay khi bạn nhập.',
              ),
            )
          else if (_items != null && _items!.isEmpty && !_loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Chưa tìm thấy. Hãy thử tên khác.'),
            )
          else if (_items != null)
            for (final place in _items!) ...[
              ListTile(
                key: ValueKey('group-place-${place.id}'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                leading: const Icon(Icons.place_outlined),
                title: Text(place.name),
                subtitle: Text(
                  poiTypeLabel(place.type),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.pop(context, place),
              ),
              const Divider(height: 1),
            ],
        ],
      ),
    ),
  );
}
