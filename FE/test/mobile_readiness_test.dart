import 'dart:async';
import 'dart:convert';

import 'package:davel_trace/core/config/api_config.dart';
import 'package:davel_trace/features/groups/data/group_chat_socket.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _FakeWebSocketSink implements WebSocketSink {
  final sent = <dynamic>[];
  bool closed = false;

  @override
  void add(dynamic data) => sent.add(data);

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future addStream(Stream stream) async {
    await for (final item in stream) {
      sent.add(item);
    }
  }

  @override
  Future close([int? closeCode, String? closeReason]) async {
    closed = true;
  }

  @override
  Future get done => Future<void>.value();
}

class _FakeWebSocketChannel extends StreamChannelMixin<dynamic>
    implements WebSocketChannel {
  final incoming = StreamController<dynamic>.broadcast();
  final _sink = _FakeWebSocketSink();

  List<dynamic> get sent => _sink.sent;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  String? get protocol => null;

  @override
  Future<void> get ready => Future<void>.value();

  @override
  WebSocketSink get sink => _sink;

  @override
  Stream<dynamic> get stream => incoming.stream;
}

void main() {
  test('ApiConfig.webSocketUri maps HTTP/HTTPS origins to WS/WSS cleanly', () {
    expect(
      ApiConfig.webSocketUri(
        '/v1/trip-groups/trip-1/chat/ws',
        base: 'http://10.0.2.2:8000',
      ).toString(),
      'ws://10.0.2.2:8000/v1/trip-groups/trip-1/chat/ws',
    );
    expect(
      ApiConfig.webSocketUri(
        '/v1/trip-groups/trip-1/chat/ws',
        base: 'https://davel.azurecontainerapps.io',
      ).toString(),
      'wss://davel.azurecontainerapps.io/v1/trip-groups/trip-1/chat/ws',
    );
  });

  test(
    'GroupChatSocket authenticates via first frame and emits live events',
    () async {
      final channel = _FakeWebSocketChannel();
      Uri? requestedUri;
      final events = <Map<String, dynamic>>[];

      final socket = GroupChatSocket(
        tripId: 'trip-42',
        tokenProvider: () => 'jwt-token-demo',
        baseUrl: 'https://api.example.com',
        onEvent: events.add,
        channelFactory: (uri) {
          requestedUri = uri;
          return channel;
        },
      );

      socket.start();
      expect(
        requestedUri.toString(),
        'wss://api.example.com/v1/trip-groups/trip-42/chat/ws',
      );
      expect(requestedUri?.queryParameters, isEmpty);
      expect(jsonDecode(channel.sent.single as String), {
        'type': 'auth',
        'token': 'jwt-token-demo',
      });

      channel.incoming.add(
        jsonEncode({'type': 'connected', 'trip_id': 'trip-42'}),
      );
      await Future<void>.delayed(Duration.zero);
      expect(socket.connected.value, isTrue);

      channel.incoming.add(
        jsonEncode({
          'type': 'message',
          'item': {'id': 'm-1', 'text': 'Gặp lúc 7h ở Cầu Rồng'},
        }),
      );
      await Future<void>.delayed(Duration.zero);
      expect(events, hasLength(1));
      expect(events.single['type'], 'message');
      expect((events.single['item'] as Map)['text'], 'Gặp lúc 7h ở Cầu Rồng');

      socket.dispose();
      await channel.incoming.close();
    },
  );
}
