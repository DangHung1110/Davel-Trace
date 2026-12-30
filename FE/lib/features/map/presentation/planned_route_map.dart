import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../management/management.dart';
import '../../planning/domain/models.dart';
import '../../planning/domain/plan_days.dart';
import 'map_screen.dart';
import 'map_stop.dart';

class PlannedRouteMap extends StatefulWidget {
  const PlannedRouteMap({
    super.key,
    required this.plan,
    required this.tripId,
    required this.repository,
    required this.title,
    required this.onBack,
    this.onOpenTrips,
    this.resolvePlace,
    this.isDraft = false,
    this.isActive = true,
    this.hasFloatingDock = false,
    this.initialDay,
    this.extraStops = const [],
    this.extraStopsDay,
    this.focusStopIndex,
    this.focusStopTrigger = 0,
    this.onTripCompleted,
  });

  final PlanAlternative plan;
  final String tripId;
  final ManagementRepository repository;
  final String title;
  final VoidCallback onBack;
  final VoidCallback? onOpenTrips;
  final Future<PoiItem?> Function(String)? resolvePlace;
  final bool isDraft;
  final bool isActive;
  final bool hasFloatingDock;
  final int? initialDay;
  final List<(String, MapStop)> extraStops;
  final int? extraStopsDay;
  final int? focusStopIndex;
  final int focusStopTrigger;
  final VoidCallback? onTripCompleted;

  @override
  State<PlannedRouteMap> createState() => _PlannedRouteMapState();
}

class _PlannedRouteMapState extends State<PlannedRouteMap> {
  late int _day = _availableDay(widget.initialDay);
  late Future<(List<MapStop>, RoutePreviewData)> _preview = _loadPreview();

  int _availableDay(int? preferred) {
    final days = widget.plan.daysInPlan;
    return days.contains(preferred) ? preferred! : days.firstOrNull ?? 1;
  }

  @override
  void didUpdateWidget(PlannedRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.plan.id != widget.plan.id ||
        oldWidget.tripId != widget.tripId ||
        oldWidget.repository != widget.repository ||
        oldWidget.initialDay != widget.initialDay ||
        oldWidget.extraStopsDay != widget.extraStopsDay ||
        !listEquals(oldWidget.extraStops, widget.extraStops) ||
        !mapEquals(oldWidget.plan.window, widget.plan.window) ||
        !listEquals(oldWidget.plan.activities, widget.plan.activities)) {
      _day = _availableDay(widget.initialDay ?? _day);
      _preview = _loadPreview();
    }
  }

  void _selectDay(int day) {
    if (day == _day) return;
    setState(() {
      _day = day;
      _preview = _loadPreview();
    });
  }

  Future<PoiItem?> _place(
    String id,
    ManagementRepository repository,
    Future<PoiItem?> Function(String)? resolve,
  ) async {
    try {
      return await (resolve != null
          ? resolve(id)
          : repository.getPoiDetails(id));
    } catch (_) {
      return null;
    }
  }

  Future<(List<MapStop>, RoutePreviewData)> _loadPreview() async {
    final activities = widget.plan.activitiesForDay(_day);
    final tripId = widget.tripId;
    final repository = widget.repository;
    final resolvePlace = widget.resolvePlace;
    final resolved = await Future.wait(
      activities.indexed.map((entry) async {
        final (index, activity) = entry;
        final id = activity['poi_id']?.toString();
        if (id == null || id.isEmpty) return null;
        final place = await _place(id, repository, resolvePlace);
        if (place == null) return null;
        final start = (activity['start'] ?? activity['start_time'] ?? '')
            .toString();
        final end = (activity['end'] ?? activity['end_time'] ?? '').toString();
        final category = place.type;
        final stop = MapStop(
          id: 'draft-$index',
          title: (activity['name'] ?? activity['title'] ?? place.name)
              .toString(),
          subtitle: poiTypeLabel(category),
          time: start,
          durationMinutes: math.max(0, _minutes(end) - _minutes(start)),
          latitude: place.latitude,
          longitude: place.longitude,
          icon: categoryIcon(category),
          color: categoryColor(category),
        );
        return stop.hasLocation ? (id, stop) : null;
      }),
    );
    final places = resolved.whereType<(String, MapStop)>().toList();
    if (widget.extraStops.isNotEmpty &&
        (widget.extraStopsDay == null || widget.extraStopsDay == _day)) {
      final seenIds = places.map((entry) => entry.$1).toSet();
      final additions = <(String, MapStop)>[];
      for (final extra in widget.extraStops) {
        if (extra.$2.hasLocation && seenIds.add(extra.$1)) {
          additions.add(extra);
        }
      }
      if (additions.isNotEmpty) {
        places.addAll(additions);
        places.sort((a, b) {
          final ma = _minutes(a.$2.time);
          final mb = _minutes(b.$2.time);
          if (ma == 0 && mb == 0) return 0;
          if (ma == 0) return 1;
          if (mb == 0) return -1;
          return ma.compareTo(mb);
        });
      }
    }
    final stops = places.map((entry) => entry.$2).toList();
    final skipped = activities.length - stops.length;
    RoutePreviewData? route;
    if (stops.length >= 2 && repository is DraftRouteRepository) {
      final poiIds = places.map((entry) => entry.$1).toList();
      final draftRepo = repository as DraftRouteRepository;
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          route = await draftRepo.previewDraftRoute(tripId, poiIds);
          if (route.isRealRoute && route.geometry.length >= 2) break;
        } catch (_) {
          // Retry once on transient OSRM or network blip before falling back.
        }
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 1200));
        }
      }
    }
    return (
      stops,
      RoutePreviewData(
        source: route?.source ?? 'none',
        quality: route?.quality ?? 'unavailable',
        isRealRoute: route?.isRealRoute ?? false,
        distanceM: route?.distanceM ?? 0,
        durationS: route?.durationS ?? 0,
        geometry: route?.geometry ?? const [],
        warning: [
          ?route?.warning,
          if (skipped > 0) 'Thiếu vị trí của $skipped điểm dừng.',
          if (stops.length == 1) 'Cần ít nhất hai điểm có vị trí để vẽ tuyến.',
        ].join(' '),
      ),
    );
  }

  int _minutes(String time) {
    final parts = time.split(':');
    if (parts.length < 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }

  @override
  Widget build(BuildContext context) {
    final days = widget.plan.daysInPlan;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            if (days.length > 1)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final day in days) ...[
                        ChoiceChip(
                          key: ValueKey('map-day-$day'),
                          label: Text('Ngày $day'),
                          selected: _day == day,
                          onSelected: (_) => _selectDay(day),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ),
            Expanded(child: _buildPreview()),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview() => FutureBuilder(
    future: _preview,
    builder: (context, snapshot) {
      final ready = snapshot.connectionState == ConnectionState.done;
      final preview = ready ? snapshot.data : null;
      final hasStops = widget.plan.activitiesForDay(_day).isNotEmpty;
      if (preview != null && (preview.$1.isNotEmpty || !hasStops)) {
        return MapScreen(
          key: ValueKey(_day),
          stops: preview.$1,
          planRevision: _day,
          tripTitle: widget.title,
          routePreview: preview.$2,
          isDraft: widget.isDraft,
          isActive: widget.isActive,
          showBackButton: true,
          hasFloatingDock: widget.hasFloatingDock,
          onOpenItinerary: widget.onBack,
          onOpenTrips: widget.onOpenTrips,
          focusStopIndex: widget.focusStopIndex,
          focusStopTrigger: widget.focusStopTrigger,
          onTripCompleted: widget.onTripCompleted,
          onRetryRoute: () {
            if (!mounted) return;
            setState(() => _preview = _loadPreview());
          },
        );
      }
      return Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          leading: BackButton(onPressed: widget.onBack),
        ),
        body: Center(
          child: ready
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Chưa tải được vị trí các điểm dừng.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        key: const Key('retry-plan-preview'),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Thử lại'),
                        onPressed: () {
                          final preview = _loadPreview();
                          setState(() {
                            _preview = preview;
                          });
                        },
                      ),
                    ],
                  ),
                )
              : const CircularProgressIndicator(
                  semanticsLabel: 'Đang tải lộ trình',
                ),
        ),
      );
    },
  );
}
