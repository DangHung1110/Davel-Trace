import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../core/config/api_config.dart';

/// Real-time WebSocket client for private group chat with automatic reconnect.
class GroupChatSocket {
  GroupChatSocket({
    required this.tripId,
    required this.tokenProvider,
    required this.baseUrl,
    this.onEvent,
    this.channelFactory,
  });

  final String tripId;
  final String? Function() tokenProvider;
  final String baseUrl;
  final void Function(Map<String, dynamic> event)? onEvent;
  final WebSocketChannel Function(Uri uri)? channelFactory;

  final ValueNotifier<bool> connected = ValueNotifier<bool>(false);
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  bool _disposed = false;
  int _attempt = 0;

  void start() {
    if (_disposed) return;
    _connect();
  }

  void _connect() {
    if (_disposed) return;
    final token = tokenProvider()?.trim();
    if (token == null || token.isEmpty) return;

    _cleanupSocket();
    final uri = ApiConfig.webSocketUri(
      '/v1/trip-groups/$tripId/chat/ws',
      base: baseUrl,
    );
    try {
      final channel = (channelFactory ?? WebSocketChannel.connect)(uri);
      _channel = channel;
      channel.sink.add(jsonEncode({'type': 'auth', 'token': token}));
      _subscription = channel.stream.listen(
        _handleMessage,
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );
      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        if (!_disposed && connected.value) {
          try {
            _channel?.sink.add(jsonEncode({'type': 'ping'}));
          } catch (_) {
            _scheduleReconnect();
          }
        }
      });
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _handleMessage(dynamic raw) {
    if (_disposed) return;
    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! Map) return;
      final event = Map<String, dynamic>.from(decoded);
      final type = event['type']?.toString();
      if (type == 'connected') {
        _attempt = 0;
        if (!connected.value) connected.value = true;
        return;
      }
      if (type == 'pong') return;
      onEvent?.call(event);
    } catch (_) {
      /* Ignore malformed server frames. */
    }
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _cleanupSocket();
    if (connected.value) connected.value = false;
    if (_reconnectTimer != null) return;
    final seconds = (2 * (1 << _attempt.clamp(0, 4))).clamp(2, 30);
    _attempt = (_attempt + 1).clamp(0, 4);
    _reconnectTimer = Timer(Duration(seconds: seconds), () {
      _reconnectTimer = null;
      _connect();
    });
  }

  void _cleanupSocket() {
    _pingTimer?.cancel();
    _pingTimer = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    final current = _channel;
    _channel = null;
    if (current != null) {
      unawaited(current.sink.close().catchError((_) {}));
    }
  }

  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _cleanupSocket();
    connected.dispose();
  }
}
