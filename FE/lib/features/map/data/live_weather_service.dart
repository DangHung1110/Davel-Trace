import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/config/api_config.dart';

/// Maps a 24-hour local clock hour (0..23) to the 3D map lighting tone.
String defaultMapToneForHour(int hour) {
  final h = ((hour % 24) + 24) % 24;
  if (h >= 5 && h < 11) return 'a'; // Sáng
  if (h >= 11 && h < 16) return 'noon'; // Trưa
  if (h >= 16 && h < 19) return 'dusk'; // Chiều
  return 'b'; // Tối
}

class LiveWeatherSnapshot {
  const LiveWeatherSnapshot({
    required this.tempC,
    required this.rainProb,
    required this.isRaining,
    required this.conditionLabel,
    required this.source,
    required this.fetchedAt,
  });

  final double tempC;
  final double rainProb;
  final bool isRaining;
  final String conditionLabel;
  final String source;
  final DateTime fetchedAt;

  String get compactLabel {
    final temp = '${tempC.round()}°C';
    final pct = (rainProb * 100).round();
    if (isRaining || pct >= 40) {
      return '$temp · $conditionLabel${pct > 0 ? ' ($pct%)' : ''}';
    }
    return '$temp · $conditionLabel';
  }
}

class LiveWeatherService {
  LiveWeatherService._();

  static const double danangLat = 16.0544;
  static const double danangLon = 108.2022;
  static const Duration _cacheTtl = Duration(minutes: 10);

  static LiveWeatherSnapshot? _cached;

  static void clearCache() {
    _cached = null;
  }

  /// Fetches live Đà Nẵng weather directly from Open-Meteo (fast, avoids
  /// shared backend IP rate-limits) and falls back to backend `/v1/weather`.
  /// Returns `null` silently if offline or unavailable.
  static Future<LiveWeatherSnapshot?> fetchDanang({
    http.Client? client,
    DateTime? now,
    bool forceRefresh = false,
  }) async {
    final current = now ?? DateTime.now();
    if (!forceRefresh &&
        _cached != null &&
        current.difference(_cached!.fetchedAt) < _cacheTtl) {
      return _cached;
    }

    final ownedClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final openMeteo = await _fetchOpenMeteo(httpClient, current);
      if (openMeteo != null) {
        _cached = openMeteo;
        return openMeteo;
      }
      final backend = await _fetchBackend(httpClient, current);
      if (backend != null) {
        _cached = backend;
        return backend;
      }
      return null;
    } finally {
      if (ownedClient) httpClient.close();
    }
  }

  static Future<LiveWeatherSnapshot?> _fetchOpenMeteo(
    http.Client client,
    DateTime now,
  ) async {
    try {
      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast'
        '?latitude=$danangLat&longitude=$danangLon'
        '&current=temperature_2m,precipitation,rain,weather_code'
        '&hourly=precipitation_probability'
        '&forecast_days=1&timezone=Asia%2FBangkok',
      );
      final response = await client
          .get(uri)
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return null;
      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) return null;
      final current = body['current'];
      if (current is! Map) return null;
      final temp = (current['temperature_2m'] as num?)?.toDouble();
      if (temp == null) return null;
      final precip = (current['precipitation'] as num?)?.toDouble() ?? 0.0;
      final rain = (current['rain'] as num?)?.toDouble() ?? 0.0;
      final code = (current['weather_code'] as num?)?.toInt() ?? 0;

      var rainProb = 0.0;
      final hourly = body['hourly'];
      if (hourly is Map && hourly['precipitation_probability'] is List) {
        final probs = hourly['precipitation_probability'] as List;
        final hourIdx = now.hour.clamp(0, probs.isEmpty ? 0 : probs.length - 1);
        if (probs.isNotEmpty && probs[hourIdx] is num) {
          rainProb = ((probs[hourIdx] as num).toDouble() / 100.0).clamp(0.0, 1.0);
        }
      }

      final isRaining =
          precip > 0.1 || rain > 0.1 || (code >= 51 && code <= 99);
      return LiveWeatherSnapshot(
        tempC: temp,
        rainProb: rainProb,
        isRaining: isRaining,
        conditionLabel: _labelForWmoCode(code, isRaining: isRaining),
        source: 'open-meteo',
        fetchedAt: now,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<LiveWeatherSnapshot?> _fetchBackend(
    http.Client client,
    DateTime now,
  ) async {
    try {
      final base = ApiConfig.baseUrl.replaceAll(RegExp(r'/$'), '');
      final uri = Uri.parse(
        '$base/v1/weather?lat=$danangLat&lon=$danangLon',
      );
      final response = await client
          .get(uri)
          .timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) return null;
      final hourly = body['hourly'];
      if (hourly is! List || hourly.isEmpty) return null;
      final targetPrefix =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}T${now.hour.toString().padLeft(2, '0')}';
      Map? matched;
      for (final row in hourly.whereType<Map>()) {
        final at = row['at']?.toString() ?? '';
        if (at.startsWith(targetPrefix)) {
          matched = row;
          break;
        }
      }
      matched ??= hourly.first as Map;
      final temp = (matched['temp_c'] as num?)?.toDouble();
      if (temp == null) return null;
      final rainProb = ((matched['rain_prob'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 1.0);
      final isRaining = rainProb >= 0.5;
      return LiveWeatherSnapshot(
        tempC: temp,
        rainProb: rainProb,
        isRaining: isRaining,
        conditionLabel: isRaining
            ? 'Có mưa'
            : (rainProb >= 0.3 ? 'Nhiều mây' : 'Ít mây'),
        source: body['source']?.toString() ?? 'backend',
        fetchedAt: now,
      );
    } catch (_) {
      return null;
    }
  }

  static String _labelForWmoCode(int code, {required bool isRaining}) {
    if (code >= 95) return 'Mưa dông';
    if (code >= 80 || (code >= 61 && code <= 67)) return 'Có mưa';
    if (code >= 51 && code <= 57) return 'Mưa nhẹ';
    if (isRaining) return 'Có mưa';
    if (code == 0 || code == 1) return 'Trời quang';
    if (code == 2 || code == 3) return 'Nhiều mây';
    if (code == 45 || code == 48) return 'Sương nhẹ';
    return 'Ổn định';
  }
}
