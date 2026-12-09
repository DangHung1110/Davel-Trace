import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../errors/api_exception.dart';
import '../observability/correlation_id.dart';

class ApiClient {
  ApiClient({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;
  String? _accessToken;
  String? _refreshedFromToken;
  String? _refreshedToToken;
  Future<String?>? _refreshInFlight;
  String? _refreshingToken;
  int _clearGeneration = 0;
  Future<String?> Function()? onUnauthorized;

  String? get accessToken => _accessToken;
  set accessToken(String? value) {
    if (value == null) {
      _clearGeneration++;
      _refreshedFromToken = null;
      _refreshedToToken = null;
      _accessToken = null;
      return;
    }
    if (value != _accessToken) {
      if (value != _refreshedToToken) {
        _refreshedFromToken = null;
        _refreshedToToken = null;
      }
      _accessToken = value;
    }
  }

  Future<String?> _refreshToken(
    String sentToken,
    int sentClearGen,
    Future<String?> Function() refresh,
  ) {
    if (_refreshInFlight != null && _refreshingToken == sentToken) {
      return _refreshInFlight!;
    }
    late final Future<String?> task;
    task = () async {
      try {
        final replacement = await refresh();
        if (replacement != null &&
            _clearGeneration == sentClearGen &&
            (_accessToken == sentToken || _accessToken == replacement)) {
          _refreshedFromToken = sentToken;
          _refreshedToToken = replacement;
          _accessToken = replacement;
          return replacement;
        }
        return null;
      } finally {
        if (identical(_refreshInFlight, task)) {
          _refreshInFlight = null;
          _refreshingToken = null;
        }
      }
    }();
    _refreshingToken = sentToken;
    _refreshInFlight = task;
    return task;
  }

  String? _header(Map<String, String> headers, String name) {
    final wanted = name.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == wanted) return entry.value;
    }
    return null;
  }

  Future<dynamic> get(
    String path, {
    Map<String, String>? query,
    Map<String, String>? headers,
  }) => _send('GET', path, query: query, extraHeaders: headers);

  Future<dynamic> post(
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) => _send('POST', path, body: body, extraHeaders: headers);

  Future<dynamic> patch(
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) => _send('PATCH', path, body: body, extraHeaders: headers);

  Future<dynamic> put(
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) => _send('PUT', path, body: body, extraHeaders: headers);

  Future<dynamic> delete(
    String path, {
    Map<String, String>? query,
    Map<String, String>? headers,
  }) => _send('DELETE', path, query: query, extraHeaders: headers);

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    Map<String, String>? extraHeaders,
    bool retried = false,
  }) async {
    final uri = Uri.parse('$_baseUrl$path').replace(queryParameters: query);
    final correlationId = CorrelationId.create();
    final sentToken = _accessToken;
    final sentClearGen = _clearGeneration;
    late http.Response response;
    try {
      final headers = {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'X-Correlation-ID': correlationId,
        if (sentToken != null) 'Authorization': 'Bearer $sentToken',
        ...?extraHeaders,
      };
      response = switch (method) {
        'GET' => await _client.get(uri, headers: headers),
        'POST' => await _client.post(
          uri,
          headers: headers,
          body: jsonEncode(body),
        ),
        'PATCH' => await _client.patch(
          uri,
          headers: headers,
          body: jsonEncode(body),
        ),
        'PUT' => await _client.put(
          uri,
          headers: headers,
          body: jsonEncode(body),
        ),
        'DELETE' => await _client.delete(uri, headers: headers),
        _ => throw StateError('Unsupported method $method'),
      };
    } on http.ClientException {
      throw ApiException(
        'NETWORK_ERROR',
        'Không thể kết nối. Kiểm tra mạng rồi thử lại.',
        correlationId: correlationId,
      );
    }

    if (response.statusCode == 204) return null;
    dynamic payload;
    try {
      payload = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      payload = null;
    }
    final map = payload is Map<String, dynamic> ? payload : null;
    final rawError = map?['error'];
    final nested = rawError is Map<String, dynamic> ? rawError : null;
    final code =
        nested?['code'] as String? ?? (rawError is String ? rawError : null);
    final hasIdempotencyKey =
        _header(extraHeaders ?? const {}, 'Idempotency-Key')?.isNotEmpty ??
        false;
    final refresh = onUnauthorized;
    if (response.statusCode == 401 &&
        !retried &&
        sentToken != null &&
        _clearGeneration == sentClearGen &&
        _header(extraHeaders ?? const {}, 'Authorization') == null &&
        refresh != null &&
        !path.startsWith('/v1/auth/') &&
        (method == 'GET' ||
            code == 'AUTHENTICATION_REQUIRED' ||
            hasIdempotencyKey)) {
      // Authentication failures happen before the server handles the write.
      // Other write failures need an idempotency key before replaying.
      String? replacement;
      if (_refreshedFromToken == sentToken &&
          _refreshedToToken != null &&
          _accessToken == _refreshedToToken) {
        replacement = _refreshedToToken;
      } else if (_refreshInFlight != null && _refreshingToken == sentToken) {
        replacement = await _refreshInFlight;
      } else if (sentToken == _accessToken) {
        replacement = await _refreshToken(sentToken, sentClearGen, refresh);
      }
      if (replacement != null &&
          _clearGeneration == sentClearGen &&
          _accessToken == replacement) {
        return _send(
          method,
          path,
          query: query,
          body: body,
          extraHeaders: extraHeaders,
          retried: true,
        );
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        code ?? 'HTTP_${response.statusCode}',
        nested?['message'] as String? ??
            map?['message'] as String? ??
            'Yêu cầu không thành công.',
        statusCode: response.statusCode,
        correlationId:
            _header(response.headers, 'X-Correlation-ID') ??
            map?['correlation_id'] as String? ??
            correlationId,
      );
    }
    return payload;
  }
}
