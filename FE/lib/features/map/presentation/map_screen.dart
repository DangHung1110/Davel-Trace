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

  @override
  Widget build(BuildContext context) {
    final nextStop = widget.stops.isNotEmpty ? widget.stops.first : null;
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
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * .53,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _tripHeader(),
                    const SizedBox(height: 8),
                    _mapControls(context, constraints.maxWidth),
                    if (_mapError != null || _outsideMapCoverage) ...[
                      const SizedBox(height: 6),
                      _mapNotice(),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: PointerInterceptor(
              child: _ActiveTripCard(
                maxHeight: constraints.maxHeight * .4,
                nextStop: nextStop,
                stopCount: widget.stops.length,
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
        ],
      ),
    );
  }

  Widget _tripHeader() => PointerInterceptor(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outline),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F0F172A),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('open-map-replan-button'),
          onTap: widget.onOpenItinerary,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.sand,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.arrow_back_rounded,
                    color: AppColors.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.tripTitle ?? 'Chọn chuyến đi để xem lịch trình',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.1,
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

  Widget _mapControls(BuildContext context, double width) {
    final status = Column(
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
    );
    if (widget.isDraft) return status;
    final compact =
        width < 360 || MediaQuery.textScalerOf(context).scale(14) > 20;
    return compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [_gpsControls(), status],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: status),
              const SizedBox(width: 8),
              _gpsControls(),
            ],
          );
  }

  Widget _gpsControls() => Wrap(
    alignment: WrapAlignment.end,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 4,
    runSpacing: 4,
    children: [
      PointerInterceptor(
        child: Tooltip(
          message: _trackingRequested
              ? 'Tắt GPS trực tiếp'
              : 'Bật GPS trực tiếp',
          child: FilledButton.icon(
            key: const Key('locate-user-button'),
            icon: Icon(
              _trackingRequested
                  ? Icons.gps_off_rounded
                  : Icons.my_location_rounded,
              size: 18,
            ),
            label: Text(_trackingRequested ? 'Tắt GPS' : 'Bật GPS'),
            onPressed: _toggleTracking,
          ),
        ),
      ),
      PointerInterceptor(
        child: _RoundMapButton(
          key: const Key('follow-user-button'),
          icon: _followUser
              ? Icons.gps_fixed_rounded
              : Icons.gps_not_fixed_rounded,
          tooltip: 'Về vị trí của tôi',
          onPressed: _userLocation == null ? null : _recenter,
        ),
      ),
    ],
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

class _ActiveTripCard extends StatelessWidget {
  const _ActiveTripCard({
    required this.maxHeight,
    required this.nextStop,
    required this.stopCount,
    required this.isPlaying,
    required this.onPlay,
    required this.onPause,
    required this.onReset,
    required this.onOpenPoi,
    required this.isDraft,
  });

  final double maxHeight;
  final MapStop? nextStop;
  final int stopCount;
  final bool isPlaying;
  final VoidCallback? onPlay;
  final VoidCallback? onPause;
  final VoidCallback onReset;
  final VoidCallback onOpenPoi;
  final bool isDraft;

  @override
  Widget build(BuildContext context) {
    final details = [
      if (nextStop?.time.trim().isNotEmpty ?? false) nextStop!.time,
      if ((nextStop?.durationMinutes ?? 0) > 0)
        'dừng ${nextStop!.durationMinutes} phút',
    ].join(' · ');
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.outline),
        boxShadow: const [
          BoxShadow(
            color: Color(0x240F172A),
            blurRadius: 22,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: AppColors.outlineStrong,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            if (stopCount == 0) ...[
              Text(
                isDraft
                    ? 'Phương án chưa có điểm xác định vị trí'
                    : 'Chuyến đi chưa có địa điểm',
                key: const Key('empty-map-message'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                isDraft
                    ? 'Quay lại để xem danh sách điểm và thử phương án khác.'
                    : 'Mở Lập lịch để xem phương án dự kiến hoặc thêm điểm vào lịch.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const Key('empty-map-open-itinerary'),
                  onPressed: onOpenPoi,
                  icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                  label: Text(isDraft ? 'Quay lại phương án' : 'Về lịch trình'),
                ),
              ),
            ] else ...[
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.sand,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      Icons.place_rounded,
                      color: AppColors.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$stopCount điểm dừng · Điểm đầu tiên',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          nextStop?.title ?? 'Chưa có điểm dừng trên bản đồ',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (details.isNotEmpty)
                          Text(
                            details,
                            style: AppTheme.numeric(
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: isDraft ? 'Quay lại phương án' : 'Xem chuyến đi',
                    onPressed: onOpenPoi,
                    icon: const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.subtle,
                    ),
                  ),
                ],
              ),
              if (onPlay != null || isPlaying) ...[
                const SizedBox(height: 12),
                OverflowBar(
                  spacing: 8,
                  overflowSpacing: 6,
                  children: [
                    FilledButton.icon(
                      key: const Key('play-car-button'),
                      onPressed: onPlay,
                      icon: Icon(
                        isPlaying
                            ? Icons.directions_car_filled_rounded
                            : Icons.play_arrow_rounded,
                        size: 19,
                      ),
                      label: Text(
                        isPlaying ? 'Đang mô phỏng' : 'Mô phỏng tuyến',
                      ),
                    ),
                    if (isPlaying)
                      IconButton.filledTonal(
                        tooltip: 'Tạm dừng',
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.surfaceLow,
                          foregroundColor: AppColors.primaryDark,
                        ),
                        onPressed: onPause,
                        icon: const Icon(Icons.pause_rounded),
                      ),
                    IconButton.filledTonal(
                      tooltip: 'Đặt lại mô phỏng',
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.surfaceLow,
                        foregroundColor: AppColors.primaryDark,
                      ),
                      onPressed: onReset,
                      icon: const Icon(Icons.restart_alt_rounded),
                    ),
                  ],
                ),
              ],
            ],
          ],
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
    decoration: BoxDecoration(
      color: AppColors.surface.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: AppColors.outline),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1C0F172A),
          blurRadius: 10,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: AppColors.primary, size: 15),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _RoundMapButton extends StatelessWidget {
  const _RoundMapButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: AppColors.surface,
      disabledBackgroundColor: AppColors.surface.withValues(alpha: 0.9),
      foregroundColor: AppColors.primary,
      disabledForegroundColor: AppColors.subtle,
      side: const BorderSide(color: AppColors.outline),
      shadowColor: const Color(0x240F172A),
      elevation: 3,
    ),
    icon: Icon(icon, size: 19),
  );
}
