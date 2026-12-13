import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../theme/app_theme.dart';
import '../../../management/domain/models.dart';
import '../../data/local_map_server.dart';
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
    this.onVectorAvailability,
    this.poiCategory = MapPoiCategory.all,
    this.focusedPlace,
    this.onPlaybackProgress,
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
  final ValueChanged<String>? onMapError;
  final VoidCallback? onMapReady;
  final ValueChanged<bool>? onCoverageChanged, onVectorAvailability;
  final MapPoiCategory poiCategory;
  final PoiItem? focusedPlace;
  final ValueChanged<double>? onPlaybackProgress;

  @override
  State<MapCanvas> createState() => _MapCanvasState();
}

class _MapCanvasState extends State<MapCanvas> {
  final _controller = MapController();
  late final MapBridgeController _bridge;
  LocalMapServer? _localServer;
  WebViewController? _vectorController;
  Timer? _vectorTimeout;
  bool _showVector = Platform.isAndroid || Platform.isIOS;
  bool _rasterReady = false;
  List<LatLng> _route = const [];
  LatLng? _carPosition;
  LatLng? _userPosition;
  Timer? _animation;
  int _animationIndex = 0;

  @override
  void initState() {
    super.initState();
    _bridge = MapBridgeController((message) {
      unawaited(_sendVectorCommand(message));
    });
    if (_showVector) {
      _syncBridge();
      unawaited(_openVectorMap());
    }
  }

  Future<void> _openVectorMap() async {
    try {
      final webView = WebViewController();
      final server = await LocalMapServer.start();
      if (!mounted) {
        await server.close();
        return;
      }
      _localServer = server;
      await webView.setBackgroundColor(const Color(0xFFEDECE6));
      await webView.setJavaScriptMode(JavaScriptMode.unrestricted);
      await webView.addJavaScriptChannel(
        'DavelNativeMap',
        onMessageReceived: (message) => _receiveVectorMessage(message.message),
      );
      await webView.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) =>
              request.isMainFrame &&
                  request.url == server.rendererUri.toString()
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onWebResourceError: (error) {
            if (error.isForMainFrame == true) _showRasterFallback();
          },
        ),
      );
      if (!mounted || !_showVector) return;
      setState(() => _vectorController = webView);
      _vectorTimeout = Timer(const Duration(seconds: 20), _showRasterFallback);
      await webView.loadRequest(server.rendererUri);
    } catch (_) {
      _showRasterFallback();
    }
  }

  Future<void> _sendVectorCommand(Map<String, dynamic> message) async {
    try {
      await _vectorController?.runJavaScript(
        'window.davelMapCommand(${jsonEncode(message)})',
      );
    } catch (_) {
      _showRasterFallback();
    }
  }

  void _receiveVectorMessage(String message) {
    if (!mounted || !_showVector) return;
    final Object? data;
    try {
      data = jsonDecode(message);
    } on FormatException {
      return;
    }
    if (data is! Map) return;
    switch (data['type']) {
      case 'mapReady':
        _vectorTimeout?.cancel();
        _bridge.markReady();
        widget.onVectorAvailability?.call(true);
        widget.onMapReady?.call();
      case 'mapError':
        _showRasterFallback();
      case 'mapCoverage':
        widget.onCoverageChanged?.call(data['inside'] == true);
      case 'mapUserPan':
        widget.onUserPan?.call();
      case 'mapPlaybackProgress':
        final progress = data['progress'];
        if (progress is num) {
          widget.onPlaybackProgress?.call(progress.toDouble());
        }
    }
  }

  void _showRasterFallback() {
    if (!mounted || !_showVector) return;
    _vectorTimeout?.cancel();
    _bridge.ready = false;
    setState(() => _showVector = false);
    widget.onVectorAvailability?.call(false);
    final server = _localServer;
    _localServer = null;
    if (server != null) unawaited(server.close());
  }

  void _syncBridge({MapCanvas? previous}) {
    _bridge.updateTrip(widget.stops, widget.routeRevision, widget.routePreview);
    if (widget.poiCategory != previous?.poiCategory) {
      _bridge.filterPois(widget.poiCategory);
    }
    if (widget.focusedPlace != previous?.focusedPlace) {
      _bridge.focusPlace(widget.focusedPlace);
    }
    if (previous == null ||
        widget.locateRequest != previous.locateRequest ||
        widget.userLocation != previous.userLocation ||
        widget.followUser != previous.followUser) {
      _bridge.updateLocation(
        widget.userLocation,
        follow: widget.followUser,
        recenter: previous != null
            ? previous.locateRequest != widget.locateRequest
            : widget.followUser,
      );
    }
    if (previous == null) return;
    if (widget.playRequest != previous.playRequest) {
      _bridge.command('playRoute');
    }
    if (widget.pauseRequest != previous.pauseRequest) {
      _bridge.command('pauseRoute');
    }
    if (widget.resetRequest != previous.resetRequest) {
      _bridge.command('resetRoute');
    }
  }

  @override
  void didUpdateWidget(covariant MapCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_showVector) {
      _syncBridge(previous: oldWidget);
      return;
    }
    if (!_rasterReady) return;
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
    if (oldWidget.locateRequest != widget.locateRequest ||
        oldWidget.userLocation != widget.userLocation ||
        oldWidget.followUser != widget.followUser) {
      _locateUser(recenter: oldWidget.locateRequest != widget.locateRequest);
    }
    if (oldWidget.focusedPlace != widget.focusedPlace) _focusPlace();
  }

  void _focusPlace() {
    final place = widget.focusedPlace;
    if (place == null) return;
    _controller.move(LatLng(place.latitude, place.longitude), 16.8);
  }

  void _onRasterReady() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _rasterReady = true;
      _loadRoute(autoPlay: false);
      if (widget.userLocation != null) _locateUser(recenter: widget.followUser);
      _focusPlace();
      widget.onCoverageChanged?.call(true);
      widget.onMapReady?.call();
    });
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
    if (!widget.followUser || widget.userLocation == null) {
      final points = [
        ...route,
        for (final stop in widget.stops) LatLng(stop.latitude, stop.longitude),
      ];
      if (points.length > 1) {
        _controller.fitCamera(
          CameraFit.coordinates(
            coordinates: points,
            padding: const EdgeInsets.fromLTRB(28, 100, 28, 145),
            maxZoom: 15.8,
          ),
        );
      } else if (points.isNotEmpty) {
        _controller.move(points.first, 13.2);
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
    if (widget.followUser || recenter) {
      _controller.move(point, recenter ? 15.5 : _controller.camera.zoom);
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
      widget.onPlaybackProgress?.call(_animationIndex / (_route.length - 1));
      if (_animationIndex >= _route.length - 1) timer.cancel();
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
    _animation?.cancel();
    _vectorTimeout?.cancel();
    final server = _localServer;
    if (server != null) unawaited(server.close());
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_showVector) {
      final webView = _vectorController;
      return webView == null
          ? const ColoredBox(color: Color(0xFFEDECE6))
          : WebViewWidget(controller: webView);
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
            onMapReady: _onRasterReady,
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
                if (widget.focusedPlace case final place?)
                  Marker(
                    point: LatLng(place.latitude, place.longitude),
                    width: 40,
                    height: 40,
                    child: Tooltip(
                      message: place.name,
                      child: const Icon(
                        Icons.place,
                        color: Color(0xFF2563EB),
                        size: 38,
                      ),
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
