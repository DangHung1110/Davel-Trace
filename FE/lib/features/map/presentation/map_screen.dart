import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';
import '../data/geolocator_location_provider.dart';
import '../domain/location_state.dart';
import 'map_stop.dart';
import 'widgets/map_canvas.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    required this.stops,
    required this.planRevision,
    required this.onOpenItinerary,
    this.tripTitle,
    this.routePreview,
    this.locationProvider = const GeolocatorMapLocationProvider(),
    this.isActive = true,
    this.isDraft = false,
  });

  final List<MapStop> stops;
  final int planRevision;
  final VoidCallback onOpenItinerary;
  final String? tripTitle;
  final RoutePreviewData? routePreview;
  final MapLocationProvider locationProvider;
  final bool isActive;
  final bool isDraft;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  int _playRequest = 0;
  int _pauseRequest = 0;
  int _resetRequest = 0;
  int _locateRequest = 0;
  int _reloadMapRequest = 0;
  String? _mapError;
  bool _outsideMapCoverage = false;
  bool _isPlaying = false;
  String _selectedCategory = 'all';
  bool _showRouteInfo = true;
  bool _tilt3d = true;
  String? _toneOverride;
  bool _rain = false;
  MapLocation? _userLocation;
  String? _locationMessage;
  bool _trackingRequested = false;
  bool _followUser = false;
  bool _appResumed = true;
  int _trackingGeneration = 0;
  StreamSubscription<MapLocationResult>? _positions;
  Future<void> _cancellation = Future<void>.value();
  late RoutePreviewData? _displayRoute = _routeForDisplay();

  RoutePreviewData? _routeForDisplay() {
    final route = widget.routePreview;
    if (route == null ||
        widget.stops.length < 2 ||
        route.geometry.length >= 2) {
      return route;
    }
    return RoutePreviewData(
      source: route.source,
      quality: route.quality == 'matrix_estimate'
          ? 'matrix_estimate'
          : 'interpolated',
      isRealRoute: false,
      distanceM: route.distanceM,
      durationS: route.durationS,
      geometry: [
        for (final stop in widget.stops) [stop.longitude, stop.latitude],
      ],
      warning: [
        if (route.warning case final warning? when warning.isNotEmpty) warning,
        'Đường nét đứt chỉ minh họa thứ tự điểm dừng.',
      ].join(' '),
    );
  }

  bool get _canTrack => widget.isActive && _appResumed && _trackingRequested;

  String get _gpsLabel {
    final accuracy = _userLocation?.accuracyMeters;
    return accuracy != null && accuracy.isFinite && accuracy >= 0
        ? 'GPS trực tiếp · ±${accuracy.round()} m'
        : 'GPS trực tiếp';
  }

  @override
  void initState() {
    super.initState();
    _appResumed =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  void _cancelPositions() {
    _trackingGeneration++;
    final old = _positions;
    _positions = null;
    if (old == null) return;
    _cancellation = _cancellation.then((_) async {
      try {
        await old.cancel();
      } catch (_) {
        /* Already released by platform. */
      }
    });
  }

  Future<void> _startTracking() async {
    _cancelPositions();
    final generation = _trackingGeneration;
    if (!mounted || !_canTrack) return;
    setState(() {
      _userLocation = null;
      _locationMessage = 'Đang xác định vị trí…';
    });
    await _cancellation;
    if (!mounted || !_canTrack || generation != _trackingGeneration) return;
    final provider = widget.locationProvider;

    bool isCurrent() =>
        mounted && _canTrack && generation == _trackingGeneration;

    void applyFix(MapLocation location) {
      if (!isCurrent() || !location.isValid) return;
      final previous = _userLocation;
      if (previous?.timestamp != null &&
          location.timestamp != null &&
          !location.timestamp!.isAfter(previous!.timestamp!)) {
        return;
      }
      setState(() {
        _userLocation = location;
        _locationMessage = null;
        if (previous == null && _followUser) _locateRequest++;
      });
    }

    try {
      _positions = provider.watchLocation().listen(
        (result) {
          if (!isCurrent()) return;
          final location = result.location;
          if (result.status != MapLocationStatus.located || location == null) {
            _endTracking(
              mapLocationMessage(
                result.status == MapLocationStatus.located
                    ? MapLocationStatus.unavailable
                    : result.status,
              ),
            );
            return;
          }
          applyFix(location);
        },
        onError: (Object error, StackTrace stack) {
          if (mounted && generation == _trackingGeneration) {
            _endTracking(mapLocationMessage(MapLocationStatus.unavailable));
          }
        },
        onDone: () {
          if (mounted && generation == _trackingGeneration && _canTrack) {
            _endTracking('GPS đã dừng. Bấm vị trí để thử lại.');
          }
        },
      );
      // A new watch can wait for movement. Ask for one fix in parallel so
      // restarting GPS can restore the marker while the traveler is still.
      unawaited(
        Future.sync(provider.currentLocation).then((result) {
          if (result.status == MapLocationStatus.located &&
              result.location != null &&
              _userLocation == null) {
            applyFix(result.location!);
          }
        }, onError: (Object _) {}),
      );
    } catch (_) {
      if (mounted && generation == _trackingGeneration) {
        _endTracking(mapLocationMessage(MapLocationStatus.unavailable));
      }
    }
  }

  void _endTracking(String message) {
    _cancelPositions();
    setState(() {
      _trackingRequested = false;
      _followUser = false;
      _userLocation = null;
      _locationMessage = message;
      _outsideMapCoverage = false;
    });
  }

  void _toggleTracking() {
    if (_trackingRequested) {
      _endTracking('Đã tắt GPS trực tiếp.');
    } else {
      setState(() {
        _trackingRequested = true;
        _followUser = true;
      });
      unawaited(_startTracking());
    }
  }

  void _recenter() {
    if (_userLocation == null) return;
    setState(() {
      _followUser = true;
      _locateRequest++;
    });
  }

  void _releaseCamera() {
    if (_followUser && mounted) setState(() => _followUser = false);
  }

  void _suspendTracking() {
    _cancelPositions();
    _userLocation = null;
    if (_trackingRequested) _locationMessage = 'GPS tạm dừng.';
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    if (_canTrack) {
      unawaited(_startTracking());
    } else {
      setState(_suspendTracking);
    }
  }

  void _play() => setState(() {
    _playRequest++;
    _isPlaying = true;
  });

  void _pause() => setState(() {
    _pauseRequest++;
    _isPlaying = false;
  });

  void _reset() => setState(() {
    _isPlaying = false;
    _resetRequest++;
  });

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routePreview != widget.routePreview ||
        !listEquals(oldWidget.stops, widget.stops)) {
      _displayRoute = _routeForDisplay();
      _isPlaying = false;
    }
    if (oldWidget.isActive != widget.isActive ||
        oldWidget.locationProvider != widget.locationProvider) {
      if (_canTrack) {
        unawaited(_startTracking());
      } else {
        _suspendTracking();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelPositions();
    super.dispose();
  }

  List<MapStop> get _filteredStops {
    if (_selectedCategory == 'all') return widget.stops;
    return widget.stops.where((stop) {
      final hay = stop.title.toLowerCase();
      return switch (_selectedCategory) {
        'beach' =>
          hay.contains('biển') ||
              hay.contains('bãi') ||
              hay.contains('sơn trà') ||
              hay.contains('mỹ khê'),
        'food' =>
          hay.contains('ăn') ||
              hay.contains('mì') ||
              hay.contains('hải sản') ||
              hay.contains('chợ') ||
              hay.contains('cà phê'),
        'checkin' =>
          hay.contains('cầu') ||
              hay.contains('bảo tàng') ||
              hay.contains('chùa') ||
              hay.contains('check'),
        _ => true,
      };
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final m2 = context.mvp2Map;
    final visibleStops = _filteredStops;
    final nextStop = visibleStops.isNotEmpty
        ? visibleStops.first
        : (widget.stops.isNotEmpty ? widget.stops.first : null);
    final lastStop = visibleStops.length >= 2 ? visibleStops.last : null;
    final isDesktop = Mvp3Breakpoints.isDesktop(MediaQuery.sizeOf(context).width);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveTone = _toneOverride ?? (isDark ? 'b' : 'a');

    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          Positioned.fill(
            child: MapCanvas(
              stops: widget.stops,
              routeRevision: widget.planRevision,
              playRequest: _playRequest,
              pauseRequest: _pauseRequest,
              resetRequest: _resetRequest,
              locateRequest: _locateRequest,
              userLocation: _userLocation,
              routePreview: _displayRoute,
              followUser: _followUser,
              onUserPan: _releaseCamera,
              reloadRequest: _reloadMapRequest,
              mapTone: effectiveTone,
              rain: _rain,
              tilt3d: _tilt3d,
              onMapError: (message) {
                if (mounted && _mapError != message) {
                  setState(() => _mapError = message);
                }
              },
              onMapReady: () {
                if (mounted && _mapError != null) {
                  setState(() => _mapError = null);
                }
              },
              onCoverageChanged: (inside) {
                if (mounted && _outsideMapCoverage == inside) {
                  setState(() => _outsideMapCoverage = !inside);
                }
              },
            ),
          ),
          // MVP2 Top Search + Category Filter Chips
          Positioned(
            top: 12,
            left: 12,
            right: isDesktop ? 64 : 12,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * .46,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _tripHeader(),
                    const SizedBox(height: 8),
                    _categoryChips(m2),
                    const SizedBox(height: 6),
                    _atmosphereChips(m2, effectiveTone),
                    if (_showRouteInfo ||
                        _locationMessage != null ||
                        _userLocation != null) ...[
                      const SizedBox(height: 6),
                      _mapStatusPills(),
                    ],
                    if (_mapError != null || _outsideMapCoverage) ...[
                      const SizedBox(height: 6),
                      _mapNotice(),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // MVP2 Right-side Map Control Stack (info, 3D, reset, locate)
          Positioned(
            right: 12,
            top: isDesktop ? 12 : 148,
            child: PointerInterceptor(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Mvp2PillGroup(
                    children: [
                      _Mvp2PillAction(
                        tooltip: 'Thông tin tuyến',
                        active: _showRouteInfo,
                        onTap: () =>
                            setState(() => _showRouteInfo = !_showRouteInfo),
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: _showRouteInfo ? m2.primary : m2.ink,
                        ),
                      ),
                      _Mvp2PillAction(
                        tooltip: 'Chế độ 3D',
                        active: _tilt3d,
                        onTap: () => setState(() => _tilt3d = !_tilt3d),
                        child: Text(
                          '3D',
                          style: Mvp2MapTokens.mono(
                            TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: _tilt3d ? m2.primary : m2.ink,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _Mvp2PillGroup(
                    children: [
                      _Mvp2PillAction(
                        tooltip: 'Đặt lại mô phỏng',
                        onTap: _reset,
                        child: Icon(
                          Icons.refresh_rounded,
                          size: 16,
                          color: m2.ink,
                        ),
                      ),
                      if (!widget.isDraft)
                        SizedBox(
                          key: const Key('follow-user-button'),
                          width: 38,
                          height: 36,
                          child: IconButton(
                            tooltip: 'Về vị trí của tôi',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(
                              width: 38,
                              height: 36,
                            ),
                            onPressed: _userLocation == null ? null : _recenter,
                            icon: Icon(
                              _followUser
                                  ? Icons.near_me_rounded
                                  : Icons.near_me_outlined,
                              size: 16,
                              color: _userLocation == null
                                  ? m2.inkSubtle
                                  : m2.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          // MVP2 Bottom Playback HUD + Day Summary Card
          Positioned(
            left: isDesktop ? null : 12,
            right: isDesktop ? null : 12,
            bottom: isDesktop ? 16 : 84,
            width: isDesktop ? 360 : null,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: PointerInterceptor(
                child: _ActiveTripCard(
                  maxHeight: constraints.maxHeight * .38,
                  tripTitle: widget.tripTitle,
                  nextStop: nextStop,
                  lastStop: lastStop,
                  stopCount: widget.stops.length,
                  routePreview: _displayRoute,
                  isPlaying: _isPlaying,
                  onPlay: (_displayRoute?.geometry.length ?? 0) >= 2
                      ? _play
                      : null,
                  onPause: _isPlaying ? _pause : null,
                  onReset: _reset,
                  onOpenPoi: widget.onOpenItinerary,
                  isDraft: widget.isDraft,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tripHeader() {
    final m2 = context.mvp2Map;
    return PointerInterceptor(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: m2.surface,
          borderRadius: BorderRadius.circular(Mvp2MapTokens.rPill),
          border: Border.all(color: m2.borderTactile, width: 1.5),
          boxShadow: m2.tactileShadow,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(Mvp2MapTokens.rPill),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 42),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    key: const Key('open-map-replan-button'),
                    onTap: widget.onOpenItinerary,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.search_rounded,
                            color: m2.inkMuted,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.tripTitle ??
                                  'Tìm điểm Đà Nẵng (Mỹ Khê, Cầu Rồng…)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: widget.tripTitle != null
                                    ? m2.ink
                                    : m2.inkMuted,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!widget.isDraft)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Tooltip(
                      message: _trackingRequested
                          ? 'Tắt GPS trực tiếp'
                          : 'Bật GPS trực tiếp',
                      child: InkWell(
                        key: const Key('locate-user-button'),
                        onTap: _toggleTracking,
                        borderRadius: BorderRadius.circular(Mvp2MapTokens.rPill),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _trackingRequested
                                ? m2.primary
                                : m2.primarySoft,
                            borderRadius: BorderRadius.circular(
                              Mvp2MapTokens.rPill,
                            ),
                          ),
                          child: Text(
                            _trackingRequested ? 'Tắt GPS' : 'Bật GPS',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Mvp2MapTokens.mono(
                              TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: _trackingRequested
                                    ? m2.primaryInk
                                    : m2.primary,
                              ),
                            ),
                          ),
                        ),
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

  Widget _categoryChips(Mvp2MapTokens m2) {
    final items = [
      ('all', 'Tất cả', null),
      ('beach', 'Biển', m2.poiBeach),
      ('food', 'Ẩm thực', m2.poiFood),
      ('checkin', 'Check-in', m2.poiCheckin),
    ];
    return PointerInterceptor(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (key, label, dotColor) in items)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Material(
                  color: _selectedCategory == key ? m2.primary : m2.surface,
                  shape: StadiumBorder(
                    side: BorderSide(color: m2.borderTactile, width: 1.5),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => setState(() => _selectedCategory = key),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (dotColor != null) ...[
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: _selectedCategory == key
                                    ? m2.primaryInk
                                    : dotColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                          ],
                          Text(
                            label,
                            style: TextStyle(
                              color: _selectedCategory == key
                                  ? m2.primaryInk
                                  : m2.ink,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _atmosphereChips(Mvp2MapTokens m2, String effectiveTone) {
    final tones = [
      ('a', 'Sáng', Icons.wb_twilight_rounded),
      ('noon', 'Trưa', Icons.wb_sunny_rounded),
      ('dusk', 'Chiều', Icons.nights_stay_outlined),
      ('b', 'Tối', Icons.dark_mode_rounded),
    ];
    return PointerInterceptor(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (toneKey, label, icon) in tones)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Material(
                  color: effectiveTone == toneKey ? m2.primary : m2.surface,
                  shape: StadiumBorder(
                    side: BorderSide(color: m2.borderTactile, width: 1.5),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: Key('map-tone-$toneKey'),
                    onTap: () => setState(() => _toneOverride = toneKey),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            icon,
                            size: 13,
                            color: effectiveTone == toneKey
                                ? m2.primaryInk
                                : m2.inkMuted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            label,
                            style: TextStyle(
                              color: effectiveTone == toneKey
                                  ? m2.primaryInk
                                  : m2.ink,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Material(
              color: _rain ? const Color(0xFF236998) : m2.surface,
              shape: StadiumBorder(
                side: BorderSide(color: m2.borderTactile, width: 1.5),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('map-rain-toggle'),
                onTap: () => setState(() => _rain = !_rain),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.water_drop_rounded,
                        size: 13,
                        color: _rain ? Colors.white : const Color(0xFF2175AA),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Mưa',
                        style: TextStyle(
                          color: _rain ? Colors.white : m2.ink,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mapStatusPills() => PointerInterceptor(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.stops.length > 1)
          _MapPill(
            icon: switch (_displayRoute?.quality) {
              'road_route' => Icons.route_rounded,
              'matrix_estimate' => Icons.straighten_rounded,
              'interpolated' => Icons.linear_scale_rounded,
              _ => Icons.offline_bolt_outlined,
            },
            label: switch (_displayRoute?.quality) {
              'road_route' =>
                'Tuyến đường · ${(_displayRoute!.distanceM / 1000).toStringAsFixed(1)} km',
              'matrix_estimate' || 'interpolated' => 'Đường nối minh họa',
              _ => 'Chưa có tuyến',
            },
          ),
        if (_locationMessage != null || _userLocation != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Semantics(
              liveRegion: true,
              child: _MapPill(
                icon: _userLocation == null
                    ? Icons.location_disabled_outlined
                    : Icons.gps_fixed,
                label: _locationMessage ?? _gpsLabel,
              ),
            ),
          ),
      ],
    ),
  );

  Widget _mapNotice() => PointerInterceptor(
    child: Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                _mapError ?? 'Vị trí GPS nằm ngoài vùng bản đồ Đà Nẵng. Bản đồ vẫn giữ ở chuyến đi của bạn.',
              ),
            ),
            if (_mapError != null)
              TextButton.icon(
                key: const Key('retry-map-button'),
                onPressed: () => setState(() {
                  _mapError = null;
                  _reloadMapRequest++;
                }),
                icon: const Icon(Icons.refresh),
                label: const Text('Tải lại bản đồ'),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Mvp2PillGroup extends StatelessWidget {
  const _Mvp2PillGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final m2 = context.mvp2Map;
    return Container(
      width: 38,
      decoration: BoxDecoration(
        color: m2.surface,
        borderRadius: BorderRadius.circular(Mvp2MapTokens.rPill),
        border: Border.all(color: m2.borderTactile, width: 1.5),
        boxShadow: m2.tactileShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, color: m2.border),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _Mvp2PillAction extends StatelessWidget {
  const _Mvp2PillAction({
    required this.tooltip,
    required this.onTap,
    required this.child,
    this.active = false,
  });

  final String tooltip;
  final VoidCallback? onTap;
  final Widget child;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final m2 = context.mvp2Map;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? m2.primarySoft : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(width: 38, height: 36, child: Center(child: child)),
        ),
      ),
    );
  }
}

class _ActiveTripCard extends StatelessWidget {
  const _ActiveTripCard({
    required this.maxHeight,
    required this.tripTitle,
    required this.nextStop,
    required this.lastStop,
    required this.stopCount,
    required this.routePreview,
    required this.isPlaying,
    required this.onPlay,
    required this.onPause,
    required this.onReset,
    required this.onOpenPoi,
    required this.isDraft,
  });

  final double maxHeight;
  final String? tripTitle;
  final MapStop? nextStop;
  final MapStop? lastStop;
  final int stopCount;
  final RoutePreviewData? routePreview;
  final bool isPlaying;
  final VoidCallback? onPlay;
  final VoidCallback? onPause;
  final VoidCallback onReset;
  final VoidCallback onOpenPoi;
  final bool isDraft;

  @override
  Widget build(BuildContext context) {
    final m2 = context.mvp2Map;
    final kmText = routePreview != null && routePreview!.distanceM > 0
        ? '${(routePreview!.distanceM / 1000).toStringAsFixed(1)} km'
        : null;
    final routeSubtitle = [
      '$stopCount điểm dừng',
      ?kmText,
      if (routePreview?.quality == 'interpolated') 'Minh họa',
    ].join(' · ');

    return Material(
      type: MaterialType.transparency,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (stopCount > 0 && (onPlay != null || isPlaying)) ...[
              // MVP2 .hud-pill playback bar
              Container(
                padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
                decoration: BoxDecoration(
                  color: m2.surface,
                  borderRadius: BorderRadius.circular(Mvp2MapTokens.rPill),
                  border: Border.all(color: m2.borderTactile, width: 1.5),
                  boxShadow: m2.tactileShadow,
                ),
                child: Row(
                  children: [
                    Flexible(
                      flex: 0,
                      child: FilledButton.icon(
                        key: const Key('play-car-button'),
                        style: FilledButton.styleFrom(
                          backgroundColor: m2.primary,
                          foregroundColor: m2.primaryInk,
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontFamily: 'Be Vietnam Pro',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onPressed: onPlay,
                        icon: Icon(
                          isPlaying
                              ? Icons.directions_car_filled_rounded
                              : Icons.play_arrow_rounded,
                          size: 15,
                        ),
                        label: Text(
                          isPlaying ? 'Đang mô phỏng' : 'Mô phỏng tuyến',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            lastStop != null && nextStop != null
                                ? '${nextStop!.title} → ${lastStop!.title}'
                                : (nextStop?.title ?? 'Lộ trình'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: m2.ink,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: isPlaying ? 0.5 : 0.2,
                              minHeight: 6,
                              backgroundColor: m2.surfaceMuted,
                              color: m2.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isPlaying)
                      IconButton(
                        tooltip: 'Tạm dừng',
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                        padding: EdgeInsets.zero,
                        onPressed: onPause,
                        icon: Icon(Icons.pause_rounded, size: 17, color: m2.ink),
                      )
                    else if (MediaQuery.textScalerOf(context).scale(14) <= 20) ...[
                      const SizedBox(width: 6),
                      Text(
                        '1x',
                        style: Mvp2MapTokens.mono(
                          TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: m2.ink,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            // MVP2 .trip-card Day Summary Card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: m2.surface,
                borderRadius: BorderRadius.circular(Mvp2MapTokens.rMd),
                border: Border.all(color: m2.borderTactile, width: 1.5),
                boxShadow: m2.tactileShadow,
              ),
              child: stopCount == 0
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isDraft
                              ? 'Phương án chưa có điểm xác định vị trí'
                              : 'Chuyến đi chưa có địa điểm',
                          key: const Key('empty-map-message'),
                          style: TextStyle(
                            color: m2.ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isDraft
                              ? 'Quay lại để xem danh sách điểm và thử phương án khác.'
                              : 'Mở Lập lịch để xem phương án dự kiến hoặc thêm điểm vào lịch.',
                          style: TextStyle(color: m2.inkMuted, fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            key: const Key('empty-map-open-itinerary'),
                            onPressed: onOpenPoi,
                            icon: const Icon(
                              Icons.add_location_alt_outlined,
                              size: 16,
                            ),
                            label: Text(
                              isDraft ? 'Quay lại phương án' : 'Về lịch trình',
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Ngày 1 · ${tripTitle ?? nextStop?.title ?? "Đà Nẵng"}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: m2.ink,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                routeSubtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Mvp2MapTokens.mono(
                                  TextStyle(
                                    color: m2.inkSubtle,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: onOpenPoi,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            child: Text(
                              isDraft ? 'Phương án' : 'Mở danh sách',
                              style: TextStyle(
                                color: m2.primary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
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
}

class _MapPill extends StatelessWidget {
  const _MapPill({required this.icon, required this.label});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) {
    final m2 = context.mvp2Map;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: m2.surface,
        borderRadius: BorderRadius.circular(Mvp2MapTokens.rPill),
        border: Border.all(color: m2.borderTactile, width: 1.5),
        boxShadow: m2.tactileShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: m2.primary, size: 14),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Mvp2MapTokens.mono(
                TextStyle(
                  color: m2.ink,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
