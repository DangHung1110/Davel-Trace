import 'dart:async';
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
  String get baseUrl => _baseUrl;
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
      response = await switch (method) {
        'GET' => _client.get(uri, headers: headers),
        'POST' => _client.post(
          uri,
          headers: headers,
          body: jsonEncode(body),
        ),
        'PATCH' => _client.patch(
          uri,
          headers: headers,
          body: jsonEncode(body),
        ),
        'PUT' => _client.put(
          uri,
          headers: headers,
          body: jsonEncode(body),
        ),
        'DELETE' => _client.delete(uri, headers: headers),
        _ => throw StateError('Unsupported method $method'),
      }.timeout(const Duration(seconds: 95));
    } on http.ClientException {
      throw ApiException(
        'NETWORK_ERROR',
        'Không thể kết nối. Kiểm tra mạng rồi thử lại.',
        correlationId: correlationId,
      );
    } on TimeoutException {
      throw ApiException(
        'NETWORK_ERROR',
        'Kết nối quá lâu. Vui lòng kiểm tra mạng và thử lại.',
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
      final rawMessage =
          nested?['message'] as String? ?? map?['message'] as String?;
      throw ApiException(
        code ?? 'HTTP_${response.statusCode}',
        _friendlyErrorMessage(
          rawMessage,
          statusCode: response.statusCode,
          code: code,
        ),
        statusCode: response.statusCode,
        correlationId:
            _header(response.headers, 'X-Correlation-ID') ??
            map?['correlation_id'] as String? ??
            correlationId,
      );
    }
    return payload;
  }

  String _friendlyErrorMessage(
    String? raw, {
    required int statusCode,
    String? code,
  }) {
    final text = raw?.trim() ?? '';
    final lower = text.toLowerCase();
    if (text.isEmpty ||
        lower == 'loi noi bo' ||
        lower == 'internal server error' ||
        statusCode >= 500 &&
            (lower.contains('traceback') ||
                lower.contains('exception') ||
                lower.contains('database') ||
                lower.contains('cơ sở dữ liệu'))) {
      return 'Hệ thống đang bận. Vui lòng thử lại sau ít phút.';
    }
    if (lower.startsWith('du lieu khong hop le') ||
        lower.startsWith('thông tin nhập chưa hợp lệ:') ||
        lower == 'yeu cau khong hop le' ||
        lower.contains('idempotency-key') ||
        lower.contains('khóa thao tác') ||
        lower.contains('remaining_from') ||
        lower.contains('day_end must follow') ||
        lower.contains('text must contain')) {
      return 'Thông tin chưa hợp lệ. Vui lòng kiểm tra lại và thử lại.';
    }
    if (lower == 'not found' || lower == 'place not found.') {
      return 'Không tìm thấy dữ liệu bạn yêu cầu.';
    }
    if (lower == 'method not allowed') {
      return 'Thao tác này hiện không khả dụng.';
    }
    if (lower.contains('catalog is temporarily unavailable') ||
        lower.contains('catalog version not found')) {
      return 'Danh mục địa điểm tạm thời chưa sẵn sàng. Vui lòng thử lại sau.';
    }
    if (lower.contains('a route requires')) {
      return 'Cần ít nhất hai địa điểm khác nhau để xem tuyến đường.';
    }
    if (lower.contains('api key') ||
        lower.contains('cấu hình backend') ||
        lower.contains('token của nhà cung cấp')) {
      return 'Trợ lý AI tạm thời chưa sẵn sàng. Bạn vẫn có thể lập lịch bằng thông tin chuyến đi.';
    }
    if (lower.contains('cổng khả thi')) {
      return 'Phương án này không còn phù hợp với lịch hiện tại. Vui lòng tạo lại phương án mới.';
    }
    if (code == 'RATE_LIMITED' || statusCode == 429) {
      return text.isNotEmpty
          ? text
          : 'Bạn thao tác quá nhanh. Vui lòng chờ một lát rồi thử lại.';
    }
    return text;
  }
}
