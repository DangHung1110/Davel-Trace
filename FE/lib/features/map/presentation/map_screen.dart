import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../shared/widgets/app_alerts.dart';
import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';
import '../data/geolocator_location_provider.dart';
import '../data/live_weather_service.dart';
import '../domain/location_state.dart';
import 'map_stop.dart';
import 'widgets/map_canvas.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    required this.stops,
    required this.planRevision,
    required this.onOpenItinerary,
    this.onOpenTrips,
    this.tripTitle,
    this.routePreview,
    this.locationProvider = const GeolocatorMapLocationProvider(),
    this.isActive = true,
    this.isDraft = false,
    this.showBackButton = false,
    this.hasFloatingDock = true,
    this.focusStopIndex,
    this.focusStopTrigger = 0,
    this.onTripCompleted,
    this.onRetryRoute,
    this.clock,
    this.weatherFetcher,
  });

  final List<MapStop> stops;
  final int planRevision;
  final VoidCallback onOpenItinerary;
  final VoidCallback? onOpenTrips;
  final String? tripTitle;
  final RoutePreviewData? routePreview;
  final MapLocationProvider locationProvider;
  final bool isActive;
  final bool isDraft;
  final bool showBackButton;
  final bool hasFloatingDock;
  final int? focusStopIndex;
  final int focusStopTrigger;
  final VoidCallback? onTripCompleted;
  final VoidCallback? onRetryRoute;
  final DateTime Function()? clock;
  final Future<LiveWeatherSnapshot?> Function()? weatherFetcher;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _DeparturePrompt {
  const _DeparturePrompt({
    required this.stopIndex,
    required this.title,
    required this.nextTitle,
    required this.departMinutes,
    required this.flexWindowMinutes,
    required this.isLastStop,
  });

  final int stopIndex;
  final String title;
  final String nextTitle;
  final int departMinutes;
  final int flexWindowMinutes;
  final bool isLastStop;
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  int _playRequest = 0;
  int _pauseRequest = 0;
  int _resetRequest = 0;
  int _continueRequest = 0;
  int _extendStopRequest = 0;
  int _locateRequest = 0;
  int _reloadMapRequest = 0;
  int _zoomInRequest = 0;
  int _zoomOutRequest = 0;
  int _focusStopRequest = 0;
  String? _mapError;
  bool _outsideMapCoverage = false;
  bool _isPlaying = false;
  bool _tilt3d = true;
  bool _hudExpanded = false;
  int _activeStopIndex = 0;
  String? _toneOverride;
  String? _simTone;
  bool _manualTone = false;
  int? _simMinutes;
  String? _simPhase;
  _DeparturePrompt? _pendingDeparture;
  double _playbackSpeed = 1.0;
  bool _rain = false;
  bool _manualRain = false;
  LiveWeatherSnapshot? _liveWeather;
  MapLocation? _userLocation;
  String? _locationMessage;
  bool _trackingRequested = false;
  bool _followUser = false;
  bool _appResumed = true;
  int _trackingGeneration = 0;
  StreamSubscription<MapLocationResult>? _positions;
  Timer? _statusDismissTimer;
  Future<void> _cancellation = Future<void>.value();
  late RoutePreviewData? _displayRoute = _routeForDisplay();

  RoutePreviewData? _routeForDisplay() {
    final route = widget.routePreview;
    if (route == null ||
        widget.stops.length < 2 ||
        route.geometry.length >= 2 ||
        route.quality == 'unavailable') {
      return route;
    }
    final distinct = <List<double>>[];
    for (final stop in widget.stops) {
      if (distinct.isEmpty ||
          (distinct.last[0] - stop.longitude).abs() > 1e-5 ||
          (distinct.last[1] - stop.latitude).abs() > 1e-5) {
        distinct.add([stop.longitude, stop.latitude]);
      }
    }
    if (distinct.length < 2) return route;
    return RoutePreviewData(
      source: route.source,
      quality: route.quality == 'matrix_estimate'
          ? 'matrix_estimate'
          : 'interpolated',
      isRealRoute: false,
      distanceM: route.distanceM,
      durationS: route.durationS,
      geometry: distinct,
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
    if (widget.focusStopIndex != null && widget.stops.isNotEmpty) {
      _activeStopIndex = widget.focusStopIndex!.clamp(
        0,
        widget.stops.length - 1,
      );
      _focusStopRequest = 1;
    }
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadLiveWeather());
  }

  Future<void> _loadLiveWeather() async {
    final fetcher = widget.weatherFetcher;
    final isRealApp = WidgetsBinding.instance is WidgetsFlutterBinding;
    if (fetcher == null && !isRealApp) return;
    try {
      final snap = await (fetcher != null
          ? fetcher()
          : LiveWeatherService.fetchDanang());
      if (!mounted || snap == null) return;
      setState(() {
        _liveWeather = snap;
        if (!_manualRain && snap.isRaining) {
          _rain = true;
        }
      });
    } catch (_) {
      // Silently skip live weather when offline or unavailable.
    }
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
    _statusDismissTimer?.cancel();
    setState(() {
      _trackingRequested = false;
      _followUser = false;
      _userLocation = null;
      _locationMessage = message;
      _outsideMapCoverage = false;
    });
    _statusDismissTimer = Timer(const Duration(milliseconds: 3200), () {
      if (mounted && !_trackingRequested && _locationMessage == message) {
        setState(() => _locationMessage = null);
      }
    });
  }

  void _toggleTracking() {
    if (_trackingRequested) {
      _endTracking('Đã tắt GPS trực tiếp.');
    } else {
      _statusDismissTimer?.cancel();
      setState(() {
        _trackingRequested = true;
        _followUser = true;
        _locationMessage = null;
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
    // On web, clicking into the embedded MapLibre iframe blurs the parent window
    // (AppLifecycleState.inactive) while the map is still visible and active.
    _appResumed = kIsWeb
        ? state != AppLifecycleState.paused &&
              state != AppLifecycleState.hidden &&
              state != AppLifecycleState.detached
        : state == AppLifecycleState.resumed;
    if (_canTrack) {
      unawaited(_startTracking());
    } else {
      setState(_suspendTracking);
    }
  }

  String _formatClock(int minutes) {
    final normalized = ((minutes % 1440) + 1440) % 1440;
    final hh = (normalized ~/ 60).toString().padLeft(2, '0');
    final mm = (normalized % 60).toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  void _cyclePlaybackSpeed() {
    setState(() {
      _playbackSpeed = _playbackSpeed == 1.0
          ? 2.0
          : _playbackSpeed == 2.0
          ? 0.5
          : 1.0;
    });
  }

  void _play() => setState(() {
    if (_pendingDeparture != null) {
      _pendingDeparture = null;
      _continueRequest++;
      _isPlaying = true;
      return;
    }
    _playRequest++;
    _isPlaying = true;
    _manualTone = false;
    _toneOverride = null;
  });

  void _confirmDeparture() => setState(() {
    _pendingDeparture = null;
    _simPhase = 'travel';
    _isPlaying = true;
    _continueRequest++;
  });

  void _extendCurrentStop() => setState(() {
    final current = _pendingDeparture;
    _pendingDeparture = null;
    _simPhase = 'dwell';
    _isPlaying = true;
    _extendStopRequest++;
    if (current != null) {
      showAppInfo(
        context,
        'Ở lại thêm ${current.flexWindowMinutes} phút tại ${current.title}.',
      );
    }
  });

  void _pause() => setState(() {
    _pauseRequest++;
    _isPlaying = false;
  });

  void _reset() => setState(() {
    _isPlaying = false;
    _activeStopIndex = 0;
    _simMinutes = null;
    _simPhase = null;
    _simTone = null;
    _pendingDeparture = null;
    _manualTone = false;
    _toneOverride = null;
    _resetRequest++;
  });

  void _stepStop(int delta) {
    if (widget.stops.isEmpty) return;
    setState(() {
      if (_isPlaying) {
        _pauseRequest++;
        _isPlaying = false;
      }
      _pendingDeparture = null;
      _activeStopIndex =
          (_activeStopIndex + delta + widget.stops.length) %
          widget.stops.length;
      _focusStopRequest++;
    });
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routePreview != widget.routePreview ||
        oldWidget.planRevision != widget.planRevision ||
        !listEquals(oldWidget.stops, widget.stops)) {
      _displayRoute = _routeForDisplay();
      _isPlaying = false;
      _simMinutes = null;
      _simPhase = null;
      _simTone = null;
      _pendingDeparture = null;
      if (_activeStopIndex >= widget.stops.length) {
        _activeStopIndex = 0;
      }
    }
    if (widget.focusStopIndex != null &&
        widget.stops.isNotEmpty &&
        (oldWidget.focusStopTrigger != widget.focusStopTrigger ||
            (oldWidget.stops.isEmpty && widget.stops.isNotEmpty))) {
      _activeStopIndex = widget.focusStopIndex!.clamp(
        0,
        widget.stops.length - 1,
      );
      _pendingDeparture = null;
      if (_isPlaying) {
        _pauseRequest++;
        _isPlaying = false;
      }
      _focusStopRequest++;
    }
    if (oldWidget.isActive != widget.isActive &&
        !widget.isActive &&
        _isPlaying) {
      _isPlaying = false;
      _pauseRequest++;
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
    _statusDismissTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _cancelPositions();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final realTimeTone = defaultMapToneForHour(
      (widget.clock ?? DateTime.now)().hour,
    );
    final effectiveTone = _toneOverride ?? _simTone ?? realTimeTone;
    final isDesktop = Mvp3Breakpoints.isDesktop(
      MediaQuery.sizeOf(context).width,
    );
    final safeStopIndex = widget.stops.isEmpty
        ? 0
        : _activeStopIndex.clamp(0, widget.stops.length - 1);
    final activeStop = widget.stops.isEmpty
        ? null
        : widget.stops[safeStopIndex];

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
              continueRequest: _continueRequest,
              extendStopRequest: _extendStopRequest,
              locateRequest: _locateRequest,
              userLocation: _userLocation,
              routePreview: _displayRoute,
              followUser: _followUser,
              onUserPan: _releaseCamera,
              reloadRequest: _reloadMapRequest,
              mapTone: effectiveTone,
              manualTone: _manualTone,
              rain: _rain,
              tilt3d: _tilt3d,
              playbackSpeed: _playbackSpeed,
              zoomInRequest: _zoomInRequest,
              zoomOutRequest: _zoomOutRequest,
              focusStopRequest: _focusStopRequest,
              focusedStop: activeStop,
              focusedStopIndex: activeStop == null ? null : safeStopIndex,
              onStopSelected: (stopIndex) {
                if (!mounted || widget.stops.isEmpty) return;
                final safeIdx = stopIndex.clamp(0, widget.stops.length - 1);
                setState(() => _activeStopIndex = safeIdx);
              },
              onStopArrived: (stopIndex, title, simMinutes, durationMinutes) {
                if (!mounted) return;
                final safeIdx = widget.stops.isEmpty
                    ? 0
                    : stopIndex.clamp(0, widget.stops.length - 1);
                final stop = widget.stops.isEmpty
                    ? null
                    : widget.stops[safeIdx];
                final displayName = title.trim().isNotEmpty
                    ? title.trim()
                    : (stop?.title ?? 'Điểm dừng ${safeIdx + 1}');
                final dur = durationMinutes > 0
                    ? durationMinutes
                    : (stop?.durationMinutes ?? 0);
                setState(() {
                  _activeStopIndex = safeIdx;
                  _simMinutes = simMinutes;
                  _simPhase = 'dwell';
                });
                final detail = dur > 0
                    ? '${_formatClock(simMinutes)} · Dừng tham quan $dur phút'
                    : 'Lúc ${_formatClock(simMinutes)} theo lịch trình';
                showArrivalAlert(
                  context,
                  placeName: displayName,
                  detail: detail,
                );
              },
              onStopReadyToDepart:
                  (
                    stopIndex,
                    title,
                    nextTitle,
                    departMinutes,
                    flexWindowMinutes,
                    isLastStop,
                  ) {
                    if (!mounted) return;
                    final safeIdx = widget.stops.isEmpty
                        ? 0
                        : stopIndex.clamp(0, widget.stops.length - 1);
                    final stop = widget.stops.isEmpty
                        ? null
                        : widget.stops[safeIdx];
                    final displayName = title.trim().isNotEmpty
                        ? title.trim()
                        : (stop?.title ?? 'Điểm dừng ${safeIdx + 1}');
                    final nextStopName = nextTitle.trim().isNotEmpty
                        ? nextTitle.trim()
                        : (safeIdx + 1 < widget.stops.length
                              ? widget.stops[safeIdx + 1].title
                              : '');
                    setState(() {
                      _activeStopIndex = safeIdx;
                      _simMinutes = departMinutes;
                      _simPhase = 'awaiting_confirm';
                      _pendingDeparture = _DeparturePrompt(
                        stopIndex: safeIdx,
                        title: displayName,
                        nextTitle: nextStopName,
                        departMinutes: departMinutes,
                        flexWindowMinutes: flexWindowMinutes,
                        isLastStop: isLastStop,
                      );
                    });
                    showAppInfo(
                      context,
                      isLastStop
                          ? 'Đã xong thời gian dự kiến tại $displayName.'
                          : 'Đã hết giờ tại $displayName — nên tiếp tục đi (±$flexWindowMinutes phút).',
                    );
                  },
              onSimulationTick: (stopIndex, phase, simMinutes, tone, _) {
                if (!mounted) return;
                final safeIdx = widget.stops.isEmpty
                    ? 0
                    : stopIndex.clamp(0, widget.stops.length - 1);
                final toneChanged = !_manualTone && _simTone != tone;
                if (_simMinutes != simMinutes ||
                    _simPhase != phase ||
                    _activeStopIndex != safeIdx ||
                    toneChanged) {
                  setState(() {
                    _activeStopIndex = safeIdx;
                    _simMinutes = simMinutes;
                    _simPhase = phase;
                    if (!_manualTone) _simTone = tone;
                  });
                }
              },
              onPlaybackFinished: () {
                if (mounted && _isPlaying) {
                  setState(() {
                    _isPlaying = false;
                    _simPhase = null;
                    _pendingDeparture = null;
                  });
                  showAppSuccess(
                    context,
                    'Đã xem xong mô phỏng lộ trình trong ngày.',
                  );
                  if (!widget.isDraft) {
                    widget.onTripCompleted?.call();
                  }
                }
              },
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
          // Top Compact Bar + Smooth Collapsible HUD Drawer (☰)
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _mvp3SearchBar(t),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: _hudExpanded ? 1 : 0,
                        child: _hudExpanded
                            ? Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _mvp3LightingSegment(t, effectiveTone),
                                    const SizedBox(height: 8),
                                    _mapStatusPills(t),
                                  ],
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                    if (!_hudExpanded &&
                        (_locationMessage != null ||
                            _userLocation != null)) ...[
                      const SizedBox(height: 8),
                      Padding(
                        padding: EdgeInsets.only(right: isDesktop ? 0 : 54),
                        child: PointerInterceptor(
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
                      ),
                    ],
                    if (_mapError != null || _outsideMapCoverage) ...[
                      const SizedBox(height: 8),
                      Padding(
                        padding: EdgeInsets.only(right: isDesktop ? 0 : 54),
                        child: _mapNotice(t),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // Right-side Map Controls (Zoom + View/GPS) — glides smoothly when HUD toggles
          AnimatedPositioned(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            right: 14,
            top: isDesktop ? 14 : (_hudExpanded ? 184 : 74),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PointerInterceptor(
                  child: _Mvp3MapControlCapsule(
                    children: [
                      _Mvp3MapControlButton(
                        key: const Key('map-zoom-in-button'),
                        tooltip: 'Phóng to',
                        onTap: () => setState(() => _zoomInRequest++),
                        child: Icon(Icons.add_rounded, size: 20, color: t.ink),
                      ),
                      _Mvp3MapControlButton(
                        key: const Key('map-zoom-out-button'),
                        tooltip: 'Thu nhỏ',
                        onTap: () => setState(() => _zoomOutRequest++),
                        child: Icon(
                          Icons.remove_rounded,
                          size: 20,
                          color: t.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                PointerInterceptor(
                  child: _Mvp3MapControlCapsule(
                    children: [
                      _Mvp3MapControlButton(
                        key: const Key('map-tilt-button'),
                        tooltip: _tilt3d
                            ? 'Chuyển góc nhìn 2D'
                            : 'Chuyển góc nhìn 3D',
                        active: _tilt3d,
                        onTap: () => setState(() => _tilt3d = !_tilt3d),
                        child: Text(
                          _tilt3d ? '3D' : '2D',
                          style: TextStyle(
                            color: _tilt3d ? t.accent : t.ink,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      _Mvp3MapControlButton(
                        key: const Key('map-reset-button'),
                        tooltip: 'Đặt lại mô phỏng',
                        onTap: _reset,
                        child: Icon(
                          Icons.refresh_rounded,
                          size: 18,
                          color: t.accent,
                        ),
                      ),
                      if (!widget.isDraft)
                        Material(
                          color: _trackingRequested
                              ? t.soft
                              : Colors.transparent,
                          child: SizedBox(
                            key: const Key('follow-user-button'),
                            width: 42,
                            height: 42,
                            child: IconButton(
                              tooltip: _userLocation != null
                                  ? 'Về vị trí của tôi'
                                  : _trackingRequested
                                  ? 'Đang xác định vị trí…'
                                  : 'Bật GPS & về vị trí của tôi',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 42,
                                height: 42,
                              ),
                              onPressed: _userLocation != null
                                  ? _recenter
                                  : (_trackingRequested
                                        ? null
                                        : _toggleTracking),
                              icon: Icon(
                                _followUser
                                    ? Icons.near_me_rounded
                                    : Icons.near_me_outlined,
                                size: 18,
                                color:
                                    _trackingRequested || _userLocation != null
                                    ? t.accent
                                    : t.ink,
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
          // Bottom Playback Pill + Active Place Card (non-stacking departure swap)
          Positioned(
            left: 14,
            right: isDesktop ? null : 14,
            bottom: isDesktop ? 20 : (widget.hasFloatingDock ? 86 : 16),
            width: isDesktop ? 402 : null,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 402),
                child: PointerInterceptor(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SizeTransition(
                        sizeFactor: animation,
                        axisAlignment: 1,
                        child: child,
                      ),
                    ),
                    child: _pendingDeparture != null
                        ? KeyedSubtree(
                            key: ValueKey(
                              'departure-${_pendingDeparture!.stopIndex}',
                            ),
                            child: _DepartureConfirmCard(
                              prompt: _pendingDeparture!,
                              earlyWindow: _formatClock(
                                _pendingDeparture!.departMinutes -
                                    _pendingDeparture!.flexWindowMinutes,
                              ),
                              lateWindow: _formatClock(
                                _pendingDeparture!.departMinutes +
                                    _pendingDeparture!.flexWindowMinutes,
                              ),
                              onContinue: _confirmDeparture,
                              onExtend: _pendingDeparture!.isLastStop
                                  ? null
                                  : _extendCurrentStop,
                            ),
                          )
                        : KeyedSubtree(
                            key: const ValueKey('active-map-sheet'),
                            child: _Mvp3MapSheet(
                              maxHeight: constraints.maxHeight * .38,
                              tripTitle: widget.tripTitle,
                              activeStop: activeStop,
                              activeIndex: _activeStopIndex,
                              stopCount: widget.stops.length,
                              routePreview: _displayRoute,
                              isPlaying: _isPlaying,
                              simClockLabel: _simMinutes == null
                                  ? null
                                  : _formatClock(_simMinutes!),
                              simPhase: _simPhase,
                              playbackSpeed: _playbackSpeed,
                              onCycleSpeed: _cyclePlaybackSpeed,
                              onPrev: widget.stops.length > 1
                                  ? () => _stepStop(-1)
                                  : null,
                              onNext: widget.stops.length > 1
                                  ? () => _stepStop(1)
                                  : null,
                              onPlay: (_displayRoute?.geometry.length ?? 0) >= 2
                                  ? _play
                                  : null,
                              onPause: _isPlaying ? _pause : null,
                              onOpenPoi: widget.onOpenItinerary,
                              onOpenTrips: widget.onOpenTrips,
                              isDraft: widget.isDraft,
                            ),
                          ),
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
          borderRadius: BorderRadius.circular(Mvp3Radii.full),
          boxShadow: t.cardShadow,
        ),
        child: Material(
          color: t.paper.withValues(alpha: 0.96),
          shape: StadiumBorder(side: BorderSide(color: t.line)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 5, 6, 5),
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
                              widget.showBackButton
                                  ? Icons.arrow_back_rounded
                                  : Icons.route_rounded,
                              color: t.accent,
                              size: 20,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                widget.tripTitle ?? 'Xem lịch trình Đà Nẵng',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: widget.tripTitle != null
                                      ? t.ink
                                      : t.muted,
                                  fontSize: 14,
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
                    const SizedBox(width: 6),
                    Tooltip(
                      message: _trackingRequested
                          ? 'Tắt GPS trực tiếp'
                          : 'Bật GPS trực tiếp',
                      child: Material(
                        color: _trackingRequested ? t.accent : t.soft,
                        shape: const StadiumBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: const Key('locate-user-button'),
                          onTap: _toggleTracking,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            child: Text(
                              _trackingRequested ? 'Tắt GPS' : 'Bật GPS',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: _trackingRequested
                                    ? t.onAccent
                                    : t.accent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  Tooltip(
                    message: _hudExpanded
                        ? 'Thu gọn bảng điều khiển bản đồ'
                        : 'Mở thời tiết, sáng tối & tuyến đường',
                    child: Material(
                      color: _hudExpanded ? t.accent : t.soft,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: const Key('map-hud-toggle'),
                        onTap: () =>
                            setState(() => _hudExpanded = !_hudExpanded),
                        child: SizedBox(
                          width: 36,
                          height: 36,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                transitionBuilder: (child, anim) =>
                                    RotationTransition(
                                      turns: Tween<double>(
                                        begin: 0.75,
                                        end: 1.0,
                                      ).animate(anim),
                                      child: FadeTransition(
                                        opacity: anim,
                                        child: child,
                                      ),
                                    ),
                                child: Icon(
                                  _hudExpanded
                                      ? Icons.close_rounded
                                      : Icons.menu_rounded,
                                  key: ValueKey(_hudExpanded),
                                  size: 18,
                                  color: _hudExpanded ? t.onAccent : t.accent,
                                ),
                              ),
                              if (!_hudExpanded &&
                                  (_rain ||
                                      _liveWeather != null ||
                                      widget.stops.length > 1))
                                Positioned(
                                  top: 7,
                                  right: 7,
                                  child: Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: _rain ? t.ocean : t.accent,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: t.paper,
                                        width: 1.2,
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _mvp3LightingSegment(Mvp3Tokens t, String effectiveTone) {
    final tones = [
      ('a', 'Sáng', Icons.wb_twilight_rounded),
      ('noon', 'Trưa', Icons.wb_sunny_rounded),
      ('dusk', 'Chiều', Icons.nights_stay_outlined),
      ('b', 'Tối', Icons.dark_mode_rounded),
    ];
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;

    Widget buildSegment(String toneKey, String label, IconData icon) {
      final active = effectiveTone == toneKey;
      return Material(
        color: active ? t.accent : Colors.transparent,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('map-tone-$toneKey'),
          onTap: () => setState(() {
            _toneOverride = toneKey;
            _manualTone = true;
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: active ? t.onAccent : t.muted),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: active ? t.onAccent : t.ink,
                      fontSize: 12.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return PointerInterceptor(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Mvp3Radii.full),
          boxShadow: t.cardShadow,
        ),
        child: Material(
          color: t.paper.withValues(alpha: 0.96),
          shape: StadiumBorder(side: BorderSide(color: t.line)),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: largeText
                ? SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < tones.length; i++) ...[
                          if (i > 0) const SizedBox(width: 4),
                          buildSegment(tones[i].$1, tones[i].$2, tones[i].$3),
                        ],
                      ],
                    ),
                  )
                : Row(
                    children: [
                      for (var i = 0; i < tones.length; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        Expanded(
                          child: buildSegment(
                            tones[i].$1,
                            tones[i].$2,
                            tones[i].$3,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _mapStatusPills(Mvp3Tokens t) => PointerInterceptor(
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (_liveWeather case final weather?)
          _MapPill(
            key: const Key('map-live-weather-pill'),
            icon: weather.isRaining
                ? Icons.umbrella_rounded
                : Icons.thermostat_rounded,
            label: weather.compactLabel,
            onTap: () => setState(() {
              _manualRain = true;
              _rain = !_rain;
            }),
          ),
        _MapPill(
          key: const Key('map-rain-toggle'),
          icon: _rain ? Icons.water_drop_rounded : Icons.water_drop_outlined,
          label: _rain ? 'Hiệu ứng mưa: Bật' : 'Mô phỏng mưa',
          onTap: () => setState(() {
            _manualRain = true;
            _rain = !_rain;
          }),
        ),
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
              'matrix_estimate' || 'interpolated' =>
                widget.onRetryRoute != null
                    ? 'Đường nối minh họa · Tải lại'
                    : 'Đường nối minh họa',
              _ => 'Chưa có tuyến',
            },
            onTap: _displayRoute?.quality != 'road_route'
                ? widget.onRetryRoute
                : null,
          ),
        if (_locationMessage != null || _userLocation != null)
          Semantics(
            liveRegion: true,
            child: _MapPill(
              icon: _userLocation == null
                  ? Icons.location_disabled_outlined
                  : Icons.gps_fixed,
              label: _locationMessage ?? _gpsLabel,
            ),
          ),
      ],
    ),
  );

  Widget _mapNotice(Mvp3Tokens t) => PointerInterceptor(
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Mvp3Radii.md),
        boxShadow: t.cardShadow,
      ),
      child: Material(
        color: t.paper.withValues(alpha: 0.97),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Mvp3Radii.md),
          side: BorderSide(color: t.line),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  _mapError ?? 'Vị trí GPS nằm ngoài vùng bản đồ Đà Nẵng. Bản đồ vẫn giữ ở chuyến đi của bạn.',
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
    ),
  );
}

class _Mvp3MapControlCapsule extends StatelessWidget {
  const _Mvp3MapControlCapsule({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Mvp3Radii.full),
        boxShadow: t.cardShadow,
      ),
      child: Material(
        color: t.paper.withValues(alpha: 0.96),
        shape: StadiumBorder(side: BorderSide(color: t.line)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 42,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Divider(height: 1, thickness: 1, color: t.line),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Mvp3MapControlButton extends StatelessWidget {
  const _Mvp3MapControlButton({
    super.key,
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
        color: active ? t.soft : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(width: 42, height: 42, child: Center(child: child)),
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
    this.onOpenTrips,
    this.simClockLabel,
    this.simPhase,
    this.playbackSpeed = 1.0,
    this.onCycleSpeed,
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
  final VoidCallback? onOpenTrips;
  final bool isDraft;
  final String? simClockLabel;
  final String? simPhase;
  final double playbackSpeed;
  final VoidCallback? onCycleSpeed;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    final kmText = routePreview != null && routePreview!.distanceM > 0
        ? '${(routePreview!.distanceM / 1000).toStringAsFixed(1)} km'
        : null;
    final stopMeta = activeStop != null
        ? [
            if (activeStop!.time.trim().isNotEmpty) activeStop!.time.trim(),
            if (activeStop!.durationMinutes > 0)
              '${activeStop!.durationMinutes} phút',
            if (activeStop!.subtitle.trim().isNotEmpty)
              activeStop!.subtitle.trim(),
            ?kmText,
          ]
        : const <String>[];
    final coordsText = activeStop != null
        ? (stopMeta.isNotEmpty
              ? stopMeta.join(' · ')
              : 'Điểm dừng ${activeIndex + 1}/$stopCount')
        : ['$stopCount điểm dừng', ?kmText].join(' · ');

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
                // Playback pill bar (MVP 3 clean surface)
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Mvp3Radii.full),
                    boxShadow: t.cardShadow,
                  ),
                  child: Material(
                    color: t.paper.withValues(alpha: 0.96),
                    shape: StadiumBorder(side: BorderSide(color: t.line)),
                    clipBehavior: Clip.antiAlias,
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
                                color: t.accent,
                              ),
                            ),
                          Flexible(
                            flex: largeText ? 1 : 0,
                            child: FilledButton(
                              key: const Key('play-car-button'),
                              style: FilledButton.styleFrom(
                                backgroundColor: t.accent,
                                foregroundColor: t.onAccent,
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
                            if (simClockLabel != null)
                              Container(
                                key: const Key('map-sim-clock'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: t.soft,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  simPhase == 'awaiting_confirm'
                                      ? '$simClockLabel · Xác nhận'
                                      : simPhase == 'dwell'
                                      ? '$simClockLabel · Dừng'
                                      : simClockLabel!,
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: t.accent,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: AppTheme.tabularFigures,
                                  ),
                                ),
                              )
                            else
                              Expanded(
                                child: Row(
                                  children: [
                                    for (
                                      var i = 0;
                                      i < stopCount.clamp(1, 8);
                                      i++
                                    ) ...[
                                      if (i > 0) const SizedBox(width: 4),
                                      Expanded(
                                        child: Container(
                                          height: 5,
                                          decoration: BoxDecoration(
                                            color: i <= activeIndex
                                                ? t.accent
                                                : t.line,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            if (simClockLabel != null) const Spacer(),
                            if (onCycleSpeed != null)
                              Tooltip(
                                message: 'Đổi tốc độ mô phỏng',
                                child: InkWell(
                                  key: const Key('map-playback-speed'),
                                  onTap: onCycleSpeed,
                                  borderRadius: BorderRadius.circular(12),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 5,
                                    ),
                                    child: Text(
                                      playbackSpeed == 0.5
                                          ? '0.5×'
                                          : '${playbackSpeed.toInt()}×',
                                      style: TextStyle(
                                        color: t.muted,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: AppTheme.tabularFigures,
                                      ),
                                    ),
                                  ),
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
                                color: t.accent,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              // Active stop summary card (MVP 3 clean surface + circular soft icon badge)
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Mvp3Radii.lg),
                  boxShadow: t.cardShadow,
                ),
                child: Material(
                  color: t.paper.withValues(alpha: 0.96),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Mvp3Radii.lg),
                    side: BorderSide(color: t.line),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: stopCount == 0
                      ? Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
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
                                style: TextStyle(color: t.muted, fontSize: 13),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  if (!isDraft && onOpenTrips != null) ...[
                                    Expanded(
                                      child: FilledButton.icon(
                                        key: const Key('empty-map-open-trips'),
                                        onPressed: onOpenTrips,
                                        icon: const Icon(
                                          Icons.view_list_rounded,
                                          size: 16,
                                        ),
                                        label: const Text(
                                          'Lịch trình của tôi',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton(
                                        key: const Key(
                                          'empty-map-open-itinerary',
                                        ),
                                        onPressed: onOpenPoi,
                                        child: const Text(
                                          'Mở chuyến này',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  ] else
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        key: const Key(
                                          'empty-map-open-itinerary',
                                        ),
                                        onPressed: onOpenPoi,
                                        icon: const Icon(
                                          Icons.calendar_today_rounded,
                                          size: 16,
                                        ),
                                        label: Text(
                                          isDraft
                                              ? 'Quay lại phương án'
                                              : 'Xem lịch trình của tôi',
                                        ),
                                      ),
                                    ),
                                ],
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
                                    color: (activeStop?.color ?? t.accent)
                                        .withValues(
                                          alpha: t.isDark ? 0.22 : 0.14,
                                        ),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    activeStop?.icon ?? Icons.place_rounded,
                                    color: activeStop?.color ?? t.accent,
                                    size: 21,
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
                                        'Đà Nẵng · Điểm ${activeIndex + 1} trên $stopCount',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: t.accent,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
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
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.3,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        coordsText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: t.muted,
                                          fontSize: 11.5,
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
                                  color: t.muted,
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

class _DepartureConfirmCard extends StatelessWidget {
  const _DepartureConfirmCard({
    required this.prompt,
    required this.earlyWindow,
    required this.lateWindow,
    required this.onContinue,
    this.onExtend,
  });

  final _DeparturePrompt prompt;
  final String earlyWindow;
  final String lateWindow;
  final VoidCallback onContinue;
  final VoidCallback? onExtend;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    return DecoratedBox(
      key: const Key('map-departure-confirm-card'),
      decoration: BoxDecoration(
        color: t.paper.withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: t.accent.withValues(alpha: 0.35), width: 1.2),
        boxShadow: t.cardShadow,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: t.soft,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    prompt.isLastStop
                        ? Icons.flag_rounded
                        : Icons.directions_rounded,
                    color: t.accent,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        prompt.isLastStop
                            ? 'Đã xong điểm cuối: ${prompt.title}'
                            : 'Hết giờ dự kiến tại ${prompt.title}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: t.ink,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        prompt.isLastStop
                            ? 'Bạn đã hoàn tất các điểm trong ngày (linh hoạt ±${prompt.flexWindowMinutes} phút: $earlyWindow – $lateWindow).'
                            : 'Nên di chuyển tới ${prompt.nextTitle.isNotEmpty ? prompt.nextTitle : 'điểm tiếp theo'} · linh hoạt ±${prompt.flexWindowMinutes} phút ($earlyWindow – $lateWindow).',
                        style: TextStyle(
                          color: t.muted,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (onExtend != null) ...[
                  Expanded(
                    flex: 4,
                    child: OutlinedButton(
                      key: const Key('map-extend-stop-button'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: onExtend,
                      child: Text(
                        '+${prompt.flexWindowMinutes} phút',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  flex: 7,
                  child: FilledButton.icon(
                    key: const Key('map-continue-route-button'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: onContinue,
                    icon: Icon(
                      prompt.isLastStop
                          ? Icons.check_circle_outline_rounded
                          : Icons.arrow_forward_rounded,
                      size: 16,
                    ),
                    label: Text(
                      prompt.isLastStop ? 'Hoàn tất chuyến' : 'Xong · Đi tiếp',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MapPill extends StatelessWidget {
  const _MapPill({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.mvp3;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: t.accent, size: 14),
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
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Mvp3Radii.full),
        boxShadow: t.cardShadow,
      ),
      child: Material(
        color: t.paper.withValues(alpha: 0.96),
        shape: StadiumBorder(side: BorderSide(color: t.line)),
        clipBehavior: Clip.antiAlias,
        child: onTap != null ? InkWell(onTap: onTap, child: content) : content,
      ),
    );
  }
}
