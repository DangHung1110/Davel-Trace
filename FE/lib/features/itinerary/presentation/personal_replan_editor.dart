import 'package:flutter/material.dart';

import '../../management/domain/models.dart';
import '../../map/map.dart';

typedef PersonalReplanInput = ({
  String remainingFrom,
  Map<String, double>? currentLocation,
});

class PersonalReplanEditor extends StatefulWidget {
  const PersonalReplanEditor({
    super.key,
    required this.trip,
    this.locationProvider = const GeolocatorMapLocationProvider(),
  });

  final Trip trip;
  final MapLocationProvider locationProvider;

  @override
  State<PersonalReplanEditor> createState() => _PersonalReplanEditorState();
}

class _PersonalReplanEditorState extends State<PersonalReplanEditor> {
  late DateTime _date;
  late TimeOfDay _time;
  MapLocation? _position;
  String? _locationError;
  bool _locating = false;

  DateTime get _start => DateUtils.dateOnly(widget.trip.startDate);
  DateTime get _end => DateUtils.dateOnly(widget.trip.endDate);
  DateTime get _daNangNow =>
      DateTime.now().toUtc().add(const Duration(hours: 7));
  bool get _canLocate => DateUtils.isSameDay(_date, _daNangNow);

  TimeOfDay get _dayStart {
    final match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)')
        .firstMatch(widget.trip.dayStart);
    return match == null
        ? const TimeOfDay(hour: 7, minute: 0)
        : TimeOfDay(hour: int.parse(match[1]!), minute: int.parse(match[2]!));
  }

  @override
  void initState() {
    super.initState();
    final now = _daNangNow;
    final today = DateUtils.dateOnly(now);
    final duringTrip = !today.isBefore(_start) && !today.isAfter(_end);
    _date = duringTrip ? today : _start;
    _time = duringTrip ? TimeOfDay.fromDateTime(now) : _dayStart;
  }

  Future<void> _locate() async {
    if (_locating || !_canLocate) return;
    setState(() {
      _locationError = null;
      _locating = true;
    });
    MapLocationResult result;
    try {
      result = await widget.locationProvider.currentLocation();
    } catch (_) {
      result = const MapLocationResult(MapLocationStatus.unavailable);
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      final position = result.location;
      _position =
          result.status == MapLocationStatus.located &&
              position?.isValid == true
          ? position
          : null;
      if (_position == null) {
        _locationError = mapLocationMessage(
          result.status == MapLocationStatus.located
              ? MapLocationStatus.unavailable
              : result.status,
        );
      }
    });
  }

  void _submit() {
    String pad(int value) => value.toString().padLeft(2, '0');
    final position = _canLocate ? _position : null;
    final accuracy = position?.accuracyMeters;
    Navigator.pop(context, (
      remainingFrom:
          '${_date.year}-${pad(_date.month)}-${pad(_date.day)}'
          'T${pad(_time.hour)}:${pad(_time.minute)}:00+07:00',
      currentLocation: position == null
          ? null
          : {
              'lat': position.latitude,
              'lon': position.longitude,
              if (accuracy != null && accuracy.isFinite && accuracy >= 0)
                'accuracy_m': accuracy,
            },
    ));
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: const Text('Lập lại phần còn lại'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Chọn ngày và giờ bắt đầu phần lịch mới theo giờ Đà Nẵng. Các điểm đã đánh dấu đã đi được giữ lại.',
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _locating || DateUtils.isSameDay(_start, _end)
                ? null
                : () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: _start,
                      lastDate: _end,
                    );
                    if (mounted && date != null && date != _date) {
                      setState(() {
                        _date = date;
                        _time = _dayStart;
                        _position = null;
                        _locationError = null;
                      });
                    }
                  },
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(localizations.formatMediumDate(_date)),
          ),
          TextButton.icon(
            onPressed: _locating
                ? null
                : () async {
                    final time = await showTimePicker(
                      context: context,
                      initialTime: _time,
                    );
                    if (mounted && time != null) setState(() => _time = time);
                  },
            icon: const Icon(Icons.schedule_outlined),
            label: Text(
              localizations.formatTimeOfDay(_time, alwaysUse24HourFormat: true),
            ),
          ),
          const SizedBox(height: 8),
          if (_canLocate)
            TextButton.icon(
              onPressed: _locating
                  ? null
                  : _position == null
                  ? _locate
                  : () => setState(() => _position = null),
              icon: Icon(
                _position == null
                    ? Icons.my_location
                    : Icons.location_off_outlined,
              ),
              label: Text(
                _locating
                    ? 'Đang lấy vị trí…'
                    : _position == null
                    ? 'Dùng vị trí hiện tại'
                    : 'Bỏ vị trí hiện tại',
              ),
            ),
          if (_position != null)
            const Text('Đã lấy vị trí xuất phát cho lần lập lịch này.'),
          if (_locationError != null)
            Text(
              _locationError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _locating ? null : _submit,
          child: const Text('Tạo phương án'),
        ),
      ],
    );
  }
}
