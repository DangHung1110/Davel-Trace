import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/config/api_config.dart';
import '../../../../theme/app_theme.dart';
import '../../../management/domain/models.dart';
import '../../domain/location_state.dart';
import '../map_stop.dart';
import 'map_bridge_controller.dart';

class MapCanvas extends StatefulWidget {
  const MapCanvas({
    super.key,
    required this.stops,
    required this.routeRevision,
    required this.playRequest,
    required this.pauseRequest,
    required this.resetRequest,
    required this.locateRequest,
    required this.userLocation,
    required this.routePreview,
    this.followUser = false,
    this.onUserPan,
    this.reloadRequest = 0,
    this.onMapError,
    this.onMapReady,
    this.onCoverageChanged,
    this.mapTone = 'a',
    this.manualTone,
    this.rain = false,
    this.tilt3d = true,
    this.playbackSpeed = 1.0,
    this.zoomInRequest = 0,
    this.zoomOutRequest = 0,
    this.focusStopRequest = 0,
    this.focusedStop,
    this.focusedStopIndex,
    this.continueRequest = 0,
    this.extendStopRequest = 0,
    this.onPlaybackFinished,
    this.onStopSelected,
    this.onStopArrived,
    this.onStopReadyToDepart,
    this.onSimulationTick,
  });

  final List<MapStop> stops;
  final int routeRevision;
  final int playRequest;
  final int pauseRequest;
  final int resetRequest;
  final int locateRequest;
  final MapLocation? userLocation;
  final RoutePreviewData? routePreview;
  final bool followUser;
  final VoidCallback? onUserPan;
  final int reloadRequest;
  final int continueRequest;
  final int extendStopRequest;
  final ValueChanged<String>? onMapError;
  final VoidCallback? onMapReady;
  final VoidCallback? onPlaybackFinished;
  final ValueChanged<int>? onStopSelected;
  final ValueChanged<bool>? onCoverageChanged;
  final void Function(
    int stopIndex,
    String title,
    int simMinutes,
    int durationMinutes,
  )?
  onStopArrived;
  final void Function(
    int stopIndex,
    String title,
    String nextTitle,
    int departMinutes,
    int flexWindowMinutes,
    bool isLastStop,
  )?
  onStopReadyToDepart;
  final void Function(
    int stopIndex,
    String phase,
    int simMinutes,
    String tone,
    double progress,
  )?
  onSimulationTick;
  final String mapTone;
  final bool? manualTone;
  final bool rain;
  final bool tilt3d;
  final double playbackSpeed;
  final int zoomInRequest;
  final int zoomOutRequest;
  final int focusStopRequest;
  final MapStop? focusedStop;
  final int? focusedStopIndex;

  @override
  State<MapCanvas> createState() => _MapCanvasState();
}

class _MapCanvasState extends State<MapCanvas> {
  // Use the real 3D MapLibre + PMTiles WebView on Android/iOS; fall back to
  // FlutterMap in headless widget tests or platforms without WebViewPlatform.
  late final bool _use3dWebView = WebViewPlatform.instance != null;

  // 3D WebView state
  WebViewController? _webView;
  MapBridgeController? _bridge;
  Timer? _loadTimeout;
  Timer? _coldStartRetryTimer;
  bool _coldStartRetried = false;

  // 2D FlutterMap fallback state (headless tests / non-WebView platforms)
  MapController? _controller;
  List<LatLng> _route = const [];
  LatLng? _carPosition;
  LatLng? _userPosition;
  Timer? _animation;
  int _animationIndex = 0;

  Uri _embedUri([int retry = 0]) =>
      Uri.parse('${ApiConfig.baseUrl}/v1/maps/embed').replace(
        queryParameters: {
          'api': ApiConfig.baseUrl,
          'tone': widget.mapTone,
          'rain': widget.rain ? '1' : '0',
          'v': '10',
          if (retry > 0) 'retry': '$retry',
        },
      );

  void _watchWebViewLoading() {
    _loadTimeout?.cancel();
    if (_bridge?.ready == true) return;
    // Allow sufficient time on cold Android WebView + Render Free backend wake-up.
    _loadTimeout = Timer(const Duration(seconds: 65), () {
      if (mounted && _bridge?.ready != true) {
        widget.onMapError?.call(
          'Bản đồ 3D chưa tải được. Kiểm tra kết nối rồi thử lại.',
        );
      }
    });
  }

  void _scheduleColdStartRetry() {
    if (_coldStartRetried || !mounted) return;
    _coldStartRetried = true;
    _coldStartRetryTimer?.cancel();
    _coldStartRetryTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted || _bridge?.ready == true) return;
      unawaited(_webView?.loadRequest(_embedUri(widget.reloadRequest + 100)));
      _watchWebViewLoading();
    });
  }

  void _handleNativeMessage(JavaScriptMessage message) {
    if (!mounted) return;
    try {
      final data = jsonDecode(message.message);
      if (data is! Map) return;
      switch (data['type']) {
        case 'mapReady':
          _loadTimeout?.cancel();
          _coldStartRetryTimer?.cancel();
          _coldStartRetried = false;
          _bridge?.markReady();
          _bridge?.setPlaybackSpeed(widget.playbackSpeed);
          if (widget.focusStopRequest > 0) {
            final stop = widget.focusedStop;
            if (stop != null && stop.hasLocation) {
              _bridge?.focusStop(
                stop.latitude,
                stop.longitude,
                stopIndex: widget.focusedStopIndex,
              );
            }
          }
          widget.onMapReady?.call();
        case 'stopSelected':
          widget.onStopSelected?.call(
            (data['stopIndex'] as num?)?.toInt() ?? 0,
          );
        case 'mapError':
          _loadTimeout?.cancel();
          widget.onMapError?.call(
            'Không tải được bản đồ 3D. Kiểm tra kết nối rồi thử lại.',
          );
        case 'mapCoverage':
          widget.onCoverageChanged?.call(data['inside'] == true);
        case 'mapUserPan':
          widget.onUserPan?.call();
        case 'routeStopArrived':
          widget.onStopArrived?.call(
            (data['stopIndex'] as num?)?.toInt() ?? 0,
            data['title']?.toString() ?? '',
            (data['simMinutes'] as num?)?.round() ?? 480,
            (data['durationMinutes'] as num?)?.round() ?? 0,
          );
        case 'routeStopReadyToDepart':
          widget.onStopReadyToDepart?.call(
            (data['stopIndex'] as num?)?.toInt() ?? 0,
            data['title']?.toString() ?? '',
            data['nextTitle']?.toString() ?? '',
            (data['departMinutes'] as num?)?.round() ?? 480,
            (data['flexWindowMinutes'] as num?)?.round() ?? 20,
            data['isLastStop'] == true,
          );
        case 'routeTick':
          widget.onSimulationTick?.call(
            (data['stopIndex'] as num?)?.toInt() ?? 0,
            data['phase']?.toString() ?? 'travel',
            (data['simMinutes'] as num?)?.round() ?? 480,
            data['tone']?.toString() ?? 'a',
            (data['progress'] as num?)?.toDouble() ?? 0.0,
          );
        case 'routeFinished':
          widget.onPlaybackFinished?.call();
      }
    } catch (_) {
      /* Ignore unrelated WebView bridge messages. */
    }
  }

  @override
  void initState() {
    super.initState();
    if (_use3dWebView) {
      _bridge = MapBridgeController((payload) {
        final encoded = jsonEncode(jsonEncode(payload));
        unawaited(
          _webView
              ?.runJavaScript(
                'window.__davelMapReceive && window.__davelMapReceive($encoded);',
              )
              .catchError((_) {}),
        );
      });
      _bridge!.updateAtmosphere(
        tone: widget.mapTone,
        rain: widget.rain,
        manual: widget.manualTone,
      );
      _bridge!.updateTilt(widget.tilt3d);
      _bridge!.updateTrip(
        widget.stops,
        widget.routeRevision,
        widget.routePreview,
      );
      _bridge!.updateLocation(
        widget.userLocation,
        follow: widget.followUser,
        recenter: widget.followUser,
      );
      _webView = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFFEDECE6))
        ..addJavaScriptChannel(
          'DavelMapNative',
          onMessageReceived: _handleNativeMessage,
        )
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) => _watchWebViewLoading(),
            onHttpError: (error) {
              final status = error.response?.statusCode;
              final uri = error.request?.uri;
              final isEmbed =
                  uri == null || uri.path.endsWith('/v1/maps/embed');
              if (isEmbed &&
                  (status == 502 || status == 503) &&
                  !_coldStartRetried) {
                _scheduleColdStartRetry();
                return;
              }
              if (isEmbed && status != null && status >= 400 && mounted) {
                _loadTimeout?.cancel();
                widget.onMapError?.call(
                  'Bản đồ 3D tạm thời chưa sẵn sàng. Hãy thử lại sau vài giây.',
                );
              }
            },
            onWebResourceError: (error) {
              if ((error.isForMainFrame ?? true) && mounted) {
                if (!_coldStartRetried) {
                  _scheduleColdStartRetry();
                  return;
                }
                _loadTimeout?.cancel();
                widget.onMapError?.call(
                  'Không kết nối được bản đồ 3D. Kiểm tra mạng rồi thử lại.',
                );
              }
            },
          ),
        )
        ..loadRequest(_embedUri());
      _watchWebViewLoading();
    } else {
      _controller = MapController();
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadRoute(autoPlay: false),
      );
    }
  }

  @override
  void didUpdateWidget(covariant MapCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_use3dWebView) {
      final bridge = _bridge!;
      if (widget.reloadRequest != oldWidget.reloadRequest) {
        bridge.ready = false;
        _coldStartRetried = false;
        _coldStartRetryTimer?.cancel();
        unawaited(_webView?.loadRequest(_embedUri(widget.reloadRequest)));
        _watchWebViewLoading();
      }
      bridge.updateAtmosphere(
        tone: widget.mapTone,
        rain: widget.rain,
        manual: widget.manualTone,
      );
      bridge.updateTilt(widget.tilt3d);
      if (widget.playbackSpeed != oldWidget.playbackSpeed) {
        bridge.setPlaybackSpeed(widget.playbackSpeed);
      }
      bridge.updateTrip(
        widget.stops,
        widget.routeRevision,
        widget.routePreview,
      );
      if (widget.playRequest != oldWidget.playRequest) {
        bridge.command('playRoute');
      }
      if (widget.continueRequest != oldWidget.continueRequest) {
        bridge.command('continueRoute');
      }
      if (widget.extendStopRequest != oldWidget.extendStopRequest) {
        bridge.command('extendStop');
      }
      if (widget.pauseRequest != oldWidget.pauseRequest) {
        bridge.command('pauseRoute');
      }
      if (widget.resetRequest != oldWidget.resetRequest) {
        bridge.command('resetRoute');
      }
      if (widget.zoomInRequest != oldWidget.zoomInRequest) {
        bridge.command('zoomIn');
      }
      if (widget.zoomOutRequest != oldWidget.zoomOutRequest) {
        bridge.command('zoomOut');
      }
      if (widget.focusStopRequest != oldWidget.focusStopRequest) {
        final stop = widget.focusedStop;
        if (stop != null && stop.hasLocation) {
          bridge.focusStop(
            stop.latitude,
            stop.longitude,
            stopIndex: widget.focusedStopIndex,
          );
        }
      }
      if (widget.locateRequest != oldWidget.locateRequest ||
          widget.userLocation != oldWidget.userLocation ||
          widget.followUser != oldWidget.followUser) {
        bridge.updateLocation(
          widget.userLocation,
          follow: widget.followUser,
          recenter: widget.locateRequest != oldWidget.locateRequest,
        );
      }
      return;
    }

    final controller = _controller!;
    if (oldWidget.routeRevision != widget.routeRevision ||
        !listEquals(oldWidget.stops, widget.stops) ||
        oldWidget.routePreview != widget.routePreview) {
      _loadRoute(autoPlay: false);
    } else if (oldWidget.resetRequest != widget.resetRequest) {
      _resetRoute();
    } else if (oldWidget.playRequest != widget.playRequest) {
      _playRoute();
    } else if (oldWidget.pauseRequest != widget.pauseRequest) {
      _pauseRoute();
    }
    if (oldWidget.zoomInRequest != widget.zoomInRequest) {
      controller.move(
        controller.camera.center,
        (controller.camera.zoom + 1).clamp(3, 19).toDouble(),
      );
    } else if (oldWidget.zoomOutRequest != widget.zoomOutRequest) {
      controller.move(
        controller.camera.center,
        (controller.camera.zoom - 1).clamp(3, 19).toDouble(),
      );
    }
    if (oldWidget.focusStopRequest != widget.focusStopRequest) {
      final stop = widget.focusedStop;
      if (stop != null && stop.hasLocation) {
        controller.move(LatLng(stop.latitude, stop.longitude), 16.0);
      }
    }
    if (oldWidget.locateRequest != widget.locateRequest ||
        oldWidget.userLocation != widget.userLocation ||
        oldWidget.followUser != widget.followUser) {
      _locateUser(recenter: oldWidget.locateRequest != widget.locateRequest);
    }
  }

  Future<void> _loadRoute({required bool autoPlay}) async {
    _pauseRoute();
    final geometry = widget.routePreview?.geometry ?? const <List<double>>[];
    final route = geometry.map((point) => LatLng(point[1], point[0])).toList();

    if (!mounted) return;
    setState(() {
      _route = route;
      _carPosition = route.isEmpty ? null : route.first;
      _animationIndex = 0;
    });
    final controller = _controller;
    if (controller != null &&
        (!widget.followUser || widget.userLocation == null)) {
      final points = [
        ...route,
        for (final stop in widget.stops) LatLng(stop.latitude, stop.longitude),
      ];
      if (points.length > 1) {
        controller.fitCamera(
          CameraFit.coordinates(
            coordinates: points,
            padding: const EdgeInsets.fromLTRB(28, 100, 28, 145),
            maxZoom: 15.8,
          ),
        );
      } else if (points.isNotEmpty) {
        controller.move(points.first, 13.2);
      }
    }
    if (autoPlay) _playRoute();
  }

  void _locateUser({bool recenter = false}) {
    final location = widget.userLocation;
    if (location == null) {
      setState(() => _userPosition = null);
      return;
    }
    final point = LatLng(location.latitude, location.longitude);
    setState(() => _userPosition = point);
    final controller = _controller;
    if (controller != null && (widget.followUser || recenter)) {
      controller.move(point, recenter ? 15.5 : controller.camera.zoom);
    }
  }

  void _playRoute() {
    if (_route.length < 2) return;
    _animation?.cancel();
    if (_animationIndex >= _route.length - 1) _animationIndex = 0;
    final step = (_route.length / 420).ceil().clamp(1, _route.length).toInt();
    _animation = Timer.periodic(const Duration(milliseconds: 60), (timer) {
      if (!mounted || _route.isEmpty) {
        timer.cancel();
        return;
      }
      _animationIndex = (_animationIndex + step)
          .clamp(0, _route.length - 1)
          .toInt();
      setState(() => _carPosition = _route[_animationIndex]);
      if (_animationIndex >= _route.length - 1) {
        timer.cancel();
        widget.onPlaybackFinished?.call();
      }
    });
  }

  void _pauseRoute() => _animation?.cancel();

  void _resetRoute() {
    _pauseRoute();
    _animationIndex = 0;
    if (_route.isNotEmpty) setState(() => _carPosition = _route.first);
  }

  @override
  void dispose() {
    _loadTimeout?.cancel();
    _coldStartRetryTimer?.cancel();
    _animation?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_use3dWebView && _webView != null) {
      return WebViewWidget(controller: _webView!);
    }
    final fallback = widget.stops
        .map((stop) => LatLng(stop.latitude, stop.longitude))
        .toList();
    final displayRoute = _route;
    return Stack(
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            onMapReady: () {
              widget.onMapReady?.call();
              if (widget.userLocation != null) {
                _locateUser(recenter: widget.followUser);
              }
            },
            onPositionChanged: (_, hasGesture) {
              if (hasGesture) widget.onUserPan?.call();
            },
            initialCenter: fallback.isEmpty
                ? const LatLng(16.0784, 108.2420)
                : fallback.first,
            initialZoom: 13.2,
          ),
          children: [
            TileLayer(
              key: ValueKey(widget.reloadRequest),
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.daveltrace.davel_trace',
              tileProvider: NetworkTileProvider(
                cachingProvider: const DisabledMapCachingProvider(),
              ),
              maxNativeZoom: 19,
            ),
            if (displayRoute.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: displayRoute,
                    color: widget.routePreview?.isRealRoute == true
                        ? AppColors.primary
                        : AppColors.warning,
                    pattern: widget.routePreview?.isRealRoute == true
                        ? const StrokePattern.solid()
                        : StrokePattern.dashed(segments: const [10, 6]),
                    strokeWidth: 5,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                for (final (index, stop) in widget.stops.indexed)
                  Marker(
                    point: LatLng(stop.latitude, stop.longitude),
                    width: 42,
                    height: 42,
                    child: _PlaceMarker(
                      number: index + 1,
                      title: stop.title,
                      color: stop.color,
                    ),
                  ),
                if (_userPosition != null)
                  Marker(
                    point: _userPosition!,
                    width: 28,
                    height: 28,
                    child: const _UserMarker(key: Key('user-location-marker')),
                  ),
                if (_carPosition != null)
                  Marker(
                    point: _carPosition!,
                    width: 34,
                    height: 34,
                    child: const _CarMarker(),
                  ),
              ],
            ),
            const RichAttributionWidget(
              showFlutterMapAttribution: false,
              attributions: [
                TextSourceAttribution('OpenStreetMap contributors'),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _PlaceMarker extends StatelessWidget {
  const _PlaceMarker({
    required this.number,
    required this.title,
    required this.color,
  });
  final int number;
  final String title;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 3),
      boxShadow: [
        BoxShadow(
          color: AppColors.ink.withValues(alpha: 0.20),
          blurRadius: 8,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    child: Tooltip(
      message: '$number. $title',
      child: Center(
        child: Text(
          '$number',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}

class _UserMarker extends StatelessWidget {
  const _UserMarker({super.key});
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: const Color(0xFF2979FF),
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 4),
      boxShadow: const [BoxShadow(color: Color(0x552979FF), blurRadius: 10)],
    ),
  );
}

class _CarMarker extends StatelessWidget {
  const _CarMarker();
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.accent,
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(color: AppColors.ink.withValues(alpha: 0.27), blurRadius: 8),
      ],
    ),
    child: const Icon(
      Icons.directions_car_filled_rounded,
      color: Colors.white,
      size: 18,
    ),
  );
}
