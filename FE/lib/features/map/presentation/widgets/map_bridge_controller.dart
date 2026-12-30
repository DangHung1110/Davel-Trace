import 'dart:convert';

import '../../../management/domain/models.dart';
import '../../domain/location_state.dart';
import '../map_stop.dart';

/// Keeps the frame alive while route data and GPS fixes change independently.
class MapBridgeController {
  MapBridgeController(this.send);
  final void Function(Map<String, dynamic>) send;
  bool ready = false;
  String? _tripSignature;
  Map<String, dynamic>? _trip;
  Map<String, dynamic> _location = {'type': 'clearUserLocation'};
  String? _atmosphereSignature;
  Map<String, dynamic>? _atmosphere;
  bool? _tilt3d;

  void updateTrip(List<MapStop> stops, int revision, RoutePreviewData? route) {
    final trip = <String, dynamic>{
      'type': 'setRoute',
      'stops': stops
          .map(
            (stop) => {
              'id': stop.id,
              'title': stop.title,
              'subtitle': stop.subtitle,
              'time': stop.time,
              'durationMinutes': stop.durationMinutes,
              'latitude': stop.latitude,
              'longitude': stop.longitude,
            },
          )
          .toList(),
      'route': route?.toJson(),
      'autoPlay': false,
    };
    final signature = jsonEncode([revision, trip]);
    if (signature == _tripSignature) return;
    _tripSignature = signature;
    _trip = trip;
    if (ready) send(trip);
  }

  void updateLocation(
    MapLocation? location, {
    required bool follow,
    bool recenter = false,
  }) {
    _location = location == null
        ? {'type': 'clearUserLocation'}
        : {
            'type': 'setUserLocation',
            'latitude': location.latitude,
            'longitude': location.longitude,
            'follow': follow,
            'recenter': recenter,
          };
    if (ready) {
      send(_location);
      _location = {..._location, 'recenter': false};
    }
  }

  void updateAtmosphere({
    required String tone,
    required bool rain,
    bool? manual,
  }) {
    final next = <String, dynamic>{
      'type': 'setAtmosphere',
      'tone': tone,
      'rain': rain,
      if (manual != null) 'manual': manual,
    };
    final signature = '$tone:$rain:$manual';
    if (signature == _atmosphereSignature) return;
    _atmosphereSignature = signature;
    _atmosphere = next;
    if (ready) send(next);
  }

  void updateTilt(bool tilt3d) {
    if (_tilt3d == tilt3d) return;
    _tilt3d = tilt3d;
    if (ready) send({'type': 'setTilt', 'tilt3d': tilt3d});
  }

  void markReady() {
    ready = true;
    if (_atmosphere case final atmosphere?) send(atmosphere);
    if (_tilt3d case final tilt3d?) send({'type': 'setTilt', 'tilt3d': tilt3d});
    if (_trip case final trip?) send(trip);
    send(_location);
    _location = {..._location, 'recenter': false};
  }

  void focusStop(double latitude, double longitude, {int? stopIndex}) {
    if (ready) {
      send({
        'type': 'focusStop',
        'latitude': latitude,
        'longitude': longitude,
        if (stopIndex != null) 'stopIndex': stopIndex,
      });
    }
  }

  void setPlaybackSpeed(double speed) {
    if (ready) {
      send({'type': 'setPlaybackSpeed', 'speed': speed});
    }
  }

  void command(String type) {
    if (ready) send({'type': type});
  }
}
