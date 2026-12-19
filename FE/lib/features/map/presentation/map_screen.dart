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
  int _zoomInRequest = 0;
  int _zoomOutRequest = 0;
  String? _mapError;
  bool _outsideMapCoverage = false;
  bool _isPlaying = false;
  bool _tilt3d = true;
  int _activeStopIndex = 0;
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
    _activeStopIndex = 0;
    _resetRequest++;
  });

  void _stepStop(int delta) {
    if (widget.stops.isEmpty) return;
    setState(() {
      _activeStopIndex =
          (_activeStopIndex + delta + widget.stops.length) %
          widget.stops.length;
    });
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routePreview != widget.routePreview ||
        !listEquals(oldWidget.stops, widget.stops)) {
      _displayRoute = _routeForDisplay();
      _isPlaying = false;
      if (_activeStopIndex >= widget.stops.length) {
        _activeStopIndex = 0;
      }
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

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveTone = _toneOverride ?? (isDark ? 'b' : 'a');
    final isDesktop = Mvp3Breakpoints.isDesktop(MediaQuery.sizeOf(context).width);
    final activeStop = widget.stops.isEmpty
        ? null
        : widget.stops[_activeStopIndex.clamp(0, widget.stops.length - 1)];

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
              zoomInRequest: _zoomInRequest,
              zoomOutRequest: _zoomOutRequest,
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
          // MVP 3 Top Search Bar (#lookup) + Lighting Tools (#tools)
          Positioned(
            top: 14,
            left: 14,
            right: isDesktop ? null : 14,
            width: isDesktop ? 402 : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * .44,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _mvp3SearchBar(t),
                    const SizedBox(height: 8),
                    _mvp3LightingTools(t, effectiveTone),
                    if (widget.stops.length > 1 ||
                        _locationMessage != null ||
                        _userLocation != null) ...[
                      const SizedBox(height: 6),
                      _mapStatusPills(t),
                    ],
                    if (_mapError != null || _outsideMapCoverage) ...[
                      const SizedBox(height: 6),
                      _mapNotice(t),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // MVP 3 Right-side Zoom & View Stack (#zoom)
          Positioned(
            right: 14,
            top: isDesktop ? 16 : 126,
            child: PointerInterceptor(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Mvp3MapPillGroup(
                    children: [
                      _Mvp3MapPillAction(
                        tooltip: 'Phóng to',
                        onTap: () => setState(() => _zoomInRequest++),
                        child: Text(
                          '+',
                          style: TextStyle(
                            color: t.ink,
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                            height: 1,
                          ),
                        ),
                      ),
                      _Mvp3MapPillAction(
                        tooltip: 'Thu nhỏ',
                        onTap: () => setState(() => _zoomOutRequest++),
                        child: Text(
                          '−',
                          style: TextStyle(
                            color: t.ink,
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                            height: 1,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _Mvp3MapPillGroup(
                    children: [
                      _Mvp3MapPillAction(
                        tooltip: 'Đổi góc nhìn 3D/2D',
                        active: _tilt3d,
                        onTap: () => setState(() => _tilt3d = !_tilt3d),
                        child: Text(
                          _tilt3d ? '2D' : '3D',
                          style: TextStyle(
                            color: _tilt3d ? t.forestText : t.ink,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      _Mvp3MapPillAction(
                        tooltip: 'Đặt lại mô phỏng',
                        onTap: _reset,
                        child: Icon(
                          Icons.refresh_rounded,
                          size: 17,
                          color: t.forestText,
                        ),
                      ),
                      if (!widget.isDraft)
                        SizedBox(
                          key: const Key('follow-user-button'),
                          width: 40,
                          height: 40,
                          child: IconButton(
                            tooltip: 'Về vị trí của tôi',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(
                              width: 40,
                              height: 40,
                            ),
                            onPressed: _userLocation == null ? null : _recenter,
                            icon: Icon(
                              _followUser
                                  ? Icons.near_me_rounded
                                  : Icons.near_me_outlined,
                              size: 17,
                              color: _userLocation == null
                                  ? t.forestMuted
                                  : t.forestText,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          // MVP 3 Bottom Playback Row + Active Place Sheet (#sheet)
          Positioned(
            left: 14,
            right: isDesktop ? null : 14,
            bottom: isDesktop ? 20 : 86,
            width: isDesktop ? 402 : null,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 402),
                child: PointerInterceptor(
                  child: _Mvp3MapSheet(
                    maxHeight: constraints.maxHeight * .38,
                    tripTitle: widget.tripTitle,
                    activeStop: activeStop,
                    activeIndex: _activeStopIndex,
                    stopCount: widget.stops.length,
                    routePreview: _displayRoute,
                    isPlaying: _isPlaying,
                    onPrev: widget.stops.length > 1
                        ? () => _stepStop(-1)
                        : null,
                    onNext: widget.stops.length > 1 ? () => _stepStop(1) : null,
                    onPlay: (_displayRoute?.geometry.length ?? 0) >= 2
                        ? _play
                        : null,
                    onPause: _isPlaying ? _pause : null,
                    onOpenPoi: widget.onOpenItinerary,
                    isDraft: widget.isDraft,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mvp3SearchBar(Mvp3Tokens t) {
    return PointerInterceptor(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: t.forestSurface,
          borderRadius: BorderRadius.circular(Mvp3Radii.full),
          border: Border.all(color: t.forestStroke, width: 1.5),
          boxShadow: t.forestTactileShadow,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(Mvp3Radii.full),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 5, 4),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      key: const Key('open-map-replan-button'),
                      onTap: widget.onOpenItinerary,
                      borderRadius: BorderRadius.circular(Mvp3Radii.full),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Icon(
                              Icons.search_rounded,
                              color: t.forestText,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                widget.tripTitle ?? 'Tìm địa điểm ở Đà Nẵng',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: widget.tripTitle != null
                                      ? t.ink
                                      : t.forestMuted,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (!widget.isDraft) ...[
                    const SizedBox(width: 4),
                    Tooltip(
                      message: _trackingRequested
                          ? 'Tắt GPS trực tiếp'
                          : 'Bật GPS trực tiếp',
                      child: InkWell(
                        key: const Key('locate-user-button'),
                        onTap: _toggleTracking,
                        borderRadius: BorderRadius.circular(Mvp3Radii.full),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _trackingRequested
                                ? t.forestText
                                : t.forestSoft,
                            borderRadius: BorderRadius.circular(Mvp3Radii.full),
                          ),
                          child: Text(
                            _trackingRequested ? 'Tắt GPS' : 'Bật GPS',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _trackingRequested
                                  ? t.onForest
                                  : t.forestText,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 5),
                  Tooltip(
                    message: _rain ? 'Tắt mô phỏng mưa' : 'Mô phỏng trời mưa',
                    child: InkWell(
                      key: const Key('map-rain-toggle'),
                      onTap: () => setState(() => _rain = !_rain),
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: _rain ? const Color(0xFF236998) : t.forestSoft,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.water_drop_rounded,
                          size: 18,
                          color: _rain ? Colors.white : t.forestText,
                        ),
                      ),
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

  Widget _mvp3LightingTools(Mvp3Tokens t, String effectiveTone) {
    final tones = [
      ('a', 'Sáng', Icons.wb_twilight_rounded),
      ('noon', 'Trưa', Icons.wb_sunny_rounded),
      ('dusk', 'Chiều', Icons.nights_stay_outlined),
      ('b', 'Tối', Icons.dark_mode_rounded),
    ];
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;

    Widget buildButton(String toneKey, String label, IconData icon) {
      final active = effectiveTone == toneKey;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: active ? t.forestText : t.forestSurface,
          borderRadius: BorderRadius.circular(Mvp3Radii.full),
          border: Border.all(color: t.forestStroke, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: t.forestStroke,
              offset: const Offset(0, 1),
              blurRadius: 0,
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(Mvp3Radii.full),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: Key('map-tone-$toneKey'),
            onTap: () => setState(() => _toneOverride = toneKey),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 14,
                      color: active ? t.onForest : t.ink,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: active ? t.onForest : t.ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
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

    if (largeText) {
      return PointerInterceptor(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < tones.length; i++) ...[
                if (i > 0) const SizedBox(width: 7),
                buildButton(tones[i].$1, tones[i].$2, tones[i].$3),
              ],
            ],
          ),
        ),
      );
    }

    return PointerInterceptor(
      child: Row(
        children: [
          for (var i = 0; i < tones.length; i++) ...[
            if (i > 0) const SizedBox(width: 7),
            Expanded(
              child: buildButton(tones[i].$1, tones[i].$2, tones[i].$3),
            ),
          ],
        ],
      ),
    );
  }

  Widget _mapStatusPills(Mvp3Tokens t) => PointerInterceptor(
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

  Widget _mapNotice(Mvp3Tokens t) => PointerInterceptor(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: t.forestSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.forestStroke, width: 1.5),
        boxShadow: t.forestTactileShadow,
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                _mapError ??
                    'Vị trí GPS nằm ngoài vùng bản đồ Đà Nẵng. Bản đồ vẫn giữ ở chuyến đi của bạn.',
                style: TextStyle(color: t.ink, fontSize: 13),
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

class _Mvp3MapPillGroup extends StatelessWidget {
  const _Mvp3MapPillGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.forestSurface,
        borderRadius: BorderRadius.circular(Mvp3Radii.full),
        border: Border.all(color: t.forestStroke, width: 1.5),
        boxShadow: t.forestTactileShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Mvp3Radii.full),
        child: SizedBox(
          width: 40,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Divider(height: 1, color: t.forestEdge),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Mvp3MapPillAction extends StatelessWidget {
  const _Mvp3MapPillAction({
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
    final t = context.mvp3;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? t.forestSoft : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(width: 40, height: 40, child: Center(child: child)),
        ),
      ),
    );
  }
}

class _Mvp3MapSheet extends StatelessWidget {
  const _Mvp3MapSheet({
    required this.maxHeight,
    required this.tripTitle,
    required this.activeStop,
    required this.activeIndex,
    required this.stopCount,
    required this.routePreview,
    required this.isPlaying,
    required this.onPrev,
    required this.onNext,
    required this.onPlay,
    required this.onPause,
    required this.onOpenPoi,
    required this.isDraft,
  });

  final double maxHeight;
  final String? tripTitle;
  final MapStop? activeStop;
  final int activeIndex;
  final int stopCount;
  final RoutePreviewData? routePreview;
  final bool isPlaying;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback? onPlay;
  final VoidCallback? onPause;
  final VoidCallback onOpenPoi;
  final bool isDraft;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    final kmText = routePreview != null && routePreview!.distanceM > 0
        ? '${(routePreview!.distanceM / 1000).toStringAsFixed(1)} km'
        : null;
    final coordsText = activeStop != null
        ? [
            '${activeStop!.latitude.toStringAsFixed(4)}° N · ${activeStop!.longitude.toStringAsFixed(4)}° E',
            ?kmText,
          ].join(' · ')
        : [
            '$stopCount điểm dừng',
            ?kmText,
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
                // MVP 3 .row playback pill
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: t.forestSurface,
                    borderRadius: BorderRadius.circular(Mvp3Radii.full),
                    border: Border.all(color: t.forestStroke, width: 1.5),
                    boxShadow: t.forestTactileShadow,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: Row(
                      children: [
                        if (!largeText && onPrev != null)
                          IconButton(
                            tooltip: 'Điểm trước',
                            constraints: const BoxConstraints.tightFor(
                              width: 34,
                              height: 36,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: onPrev,
                            icon: Icon(
                              Icons.chevron_left_rounded,
                              size: 20,
                              color: t.forestText,
                            ),
                          ),
                        Flexible(
                          flex: largeText ? 1 : 0,
                          child: FilledButton(
                            key: const Key('play-car-button'),
                            style: FilledButton.styleFrom(
                              backgroundColor: t.forestText,
                              foregroundColor: t.onForest,
                              minimumSize: const Size(0, 36),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              shape: const StadiumBorder(),
                              side: BorderSide.none,
                              textStyle: const TextStyle(
                                fontFamily: 'Be Vietnam Pro',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: isPlaying ? onPause : onPlay,
                            child: Text(
                              isPlaying ? 'Đang mô phỏng' : 'Mô phỏng tuyến',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        if (!largeText) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: Row(
                              children: [
                                for (
                                  var i = 0;
                                  i < stopCount.clamp(1, 8);
                                  i++
                                ) ...[
                                  if (i > 0) const SizedBox(width: 3),
                                  Expanded(
                                    child: Container(
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: i <= activeIndex
                                            ? t.forest
                                            : t.forestEdge,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        if (isPlaying && onPause != null)
                          IconButton(
                            tooltip: 'Tạm dừng',
                            constraints: const BoxConstraints.tightFor(
                              width: 34,
                              height: 36,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: onPause,
                            icon: Icon(
                              Icons.pause_rounded,
                              size: 18,
                              color: t.ink,
                            ),
                          )
                        else if (!largeText && onNext != null)
                          IconButton(
                            tooltip: 'Điểm tiếp',
                            constraints: const BoxConstraints.tightFor(
                              width: 34,
                              height: 36,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: onNext,
                            icon: Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: t.forestText,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              // MVP 3 section active place card
              DecoratedBox(
                decoration: BoxDecoration(
                  color: t.forestSurface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: t.forestStroke, width: 1.5),
                  boxShadow: t.forestTactileShadow,
                ),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: stopCount == 0
                      ? Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 13,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                isDraft
                                    ? 'Phương án chưa có điểm xác định vị trí'
                                    : 'Chuyến đi chưa có địa điểm',
                                key: const Key('empty-map-message'),
                                style: TextStyle(
                                  color: t.ink,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isDraft
                                    ? 'Quay lại để xem danh sách điểm và thử phương án khác.'
                                    : 'Mở Lập lịch để xem phương án dự kiến hoặc thêm điểm vào lịch.',
                                style: TextStyle(
                                  color: t.forestMuted,
                                  fontSize: 12.5,
                                ),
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
                                    isDraft
                                        ? 'Quay lại phương án'
                                        : 'Về lịch trình',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : InkWell(
                          onTap: onOpenPoi,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 15,
                              vertical: 13,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: activeStop?.color ?? t.forest,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: t.forestStroke,
                                      width: 1.5,
                                    ),
                                    boxShadow: t.forestTactileShadow,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    activeStop?.icon ?? Icons.place_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Đà Nẵng  /  Điểm ${activeIndex + 1} trên $stopCount',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: t.forestText,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        activeStop?.title ??
                                            tripTitle ??
                                            'Đà Nẵng',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: t.ink,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.3,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        coordsText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: t.forestMuted,
                                          fontSize: 11,
                                          fontFeatures: AppTheme.tabularFigures,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: t.forestMuted,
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
    final t = context.mvp3;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.forestSurface,
        borderRadius: BorderRadius.circular(Mvp3Radii.full),
        border: Border.all(color: t.forestStroke, width: 1.5),
        boxShadow: t.forestTactileShadow,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: t.forestText, size: 14),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: t.ink,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
