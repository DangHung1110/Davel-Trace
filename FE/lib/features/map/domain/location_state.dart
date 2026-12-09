class MapLocation {
  const MapLocation({
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    this.timestamp,
  });

  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final DateTime? timestamp;

  bool get isValid =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude.abs() <= 90 &&
      longitude.abs() <= 180;
}

enum MapLocationStatus {
  located,
  permissionDenied,
  serviceDisabled,
  unsupported,
  unavailable,
}

class MapLocationResult {
  const MapLocationResult(this.status, {this.location});

  final MapLocationStatus status;
  final MapLocation? location;
}

abstract interface class MapLocationProvider {
  Future<MapLocationResult> currentLocation();
  Stream<MapLocationResult> watchLocation();
}

String mapLocationMessage(MapLocationStatus status) => switch (status) {
  MapLocationStatus.located => '',
  MapLocationStatus.permissionDenied => 'Chưa được cấp quyền vị trí.',
  MapLocationStatus.serviceDisabled => 'Dịch vụ vị trí đang tắt.',
  MapLocationStatus.unsupported => 'Thiết bị không hỗ trợ định vị.',
  MapLocationStatus.unavailable => 'Không lấy được vị trí.',
};
