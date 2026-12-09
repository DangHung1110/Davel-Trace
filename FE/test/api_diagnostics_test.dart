import 'dart:async';
import 'dart:convert';

import 'package:davel_trace/core/errors/api_exception.dart';
import 'package:davel_trace/core/networking/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('sends a correlation ID and maps a flat backend error', () async {
    String? sentCorrelation;
    final client = MockClient((request) async {
      sentCorrelation = request.headers['X-Correlation-ID'];
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'error': 'DATABASE_UNAVAILABLE',
            'message': 'Dữ liệu tạm thời không khả dụng.',
          }),
        ),
        503,
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'X-Correlation-ID': 'server-correlation-1234',
        },
      );
    });
    final api = ApiClient(client: client, baseUrl: 'http://example.test');

    ApiException? failure;
    try {
      await api.get('/v1/ready');
    } on ApiException catch (error) {
      failure = error;
    }

    expect(sentCorrelation, startsWith('mobile-'));
    expect(failure?.code, 'DATABASE_UNAVAILABLE');
    expect(failure?.category, ApiFailureCategory.dependency);
    expect(failure?.correlationId, 'server-correlation-1234');
  });

  test('keeps nested error compatibility and classifies validation', () async {
    final client = MockClient(
      (_) async => http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'error': {'code': 'VALIDATION_ERROR', 'message': 'Thiếu dữ liệu.'},
          }),
        ),
        422,
        headers: {'Content-Type': 'application/json; charset=utf-8'},
      ),
    );
    final api = ApiClient(client: client, baseUrl: 'http://example.test');

    await expectLater(
      api.post('/v1/trips', body: const {}),
      throwsA(
        isA<ApiException>()
            .having((error) => error.code, 'code', 'VALIDATION_ERROR')
            .having(
              (error) => error.category,
              'category',
              ApiFailureCategory.validation,
            ),
      ),
    );
  });

  test('refreshes once and retries an idempotent protected request', () async {
    var calls = 0;
    String? retriedAuthorization;
    final client = MockClient((request) async {
      calls += 1;
      if (calls == 1) {
        return http.Response('{"error":"AUTHENTICATION_REQUIRED"}', 401);
      }
      retriedAuthorization = request.headers['Authorization'];
      return http.Response(
        '{"ok":true}',
        200,
        headers: {'Content-Type': 'application/json'},
      );
    });
    final api = ApiClient(client: client, baseUrl: 'http://example.test')
      ..accessToken = 'expired'
      ..onUnauthorized = () async => 'renewed';

    expect(await api.get('/v1/account/me'), {'ok': true});
    expect(calls, 2);
    expect(retriedAuthorization, 'Bearer renewed');
  });

  for (final method in ['POST', 'PUT', 'PATCH', 'DELETE']) {
    test(
      '$method refreshes once after the auth guard rejects the write',
      () async {
        final requests = <http.Request>[];
        var refreshed = 0;
        final api =
            ApiClient(
                baseUrl: 'http://example.test',
                client: MockClient((request) async {
                  requests.add(request);
                  return http.Response(
                    '{"error":"AUTHENTICATION_REQUIRED"}',
                    401,
                  );
                }),
              )
              ..accessToken = 'expired'
              ..onUnauthorized = () async {
                refreshed++;
                return 'renewed';
              };
        const path = '/v1/trips/trip-1';
        const body = {'title': 'Chuyến đi'};
        await expectLater(switch (method) {
          'POST' => api.post(path, body: body),
          'PUT' => api.put(path, body: body),
          'PATCH' => api.patch(path, body: body),
          _ => api.delete(path),
        }, throwsA(isA<ApiException>()));

        expect(refreshed, 1);
        expect(requests.map((request) => request.method), [method, method]);
        expect(requests.map((request) => request.headers['Authorization']), [
          'Bearer expired',
          'Bearer renewed',
        ]);
        expect(requests.last.body, requests.first.body);
      },
    );
  }

  test(
    'an ambiguous write rejection only retries with an idempotency key',
    () async {
      final requests = <http.Request>[];
      final api =
          ApiClient(
              baseUrl: 'http://example.test',
              client: MockClient((request) async {
                requests.add(request);
                return request.headers['Authorization'] == 'Bearer renewed'
                    ? http.Response('{"ok":true}', 200)
                    : http.Response('{"error":"INVALID_CREDENTIALS"}', 401);
              }),
            )
            ..accessToken = 'expired'
            ..onUnauthorized = () async => 'renewed';
      const path = '/v1/trips/trip-1/planning-requests';
      await expectLater(api.post(path), throwsA(isA<ApiException>()));
      expect(requests, hasLength(1));
      expect(await api.post(path, headers: {'idempotency-key': 'plan-key'}), {
        'ok': true,
      });
      expect(requests, hasLength(3));
      expect(requests.last.headers['idempotency-key'], 'plan-key');
    },
  );

  test('replays a late concurrent 401 after another request already refreshed the token', () async {
    final releaseSecond = Completer<void>();
    var refreshes = 0;
    var firstFinished = false;
    final authorizations = <String>[];
    final api =
        ApiClient(
            baseUrl: 'http://example.test',
            client: MockClient((request) async {
              final auth = request.headers['Authorization'] ?? '';
              authorizations.add('${request.url.path}:$auth');
              if (request.url.path == '/v1/second' &&
                  auth == 'Bearer expired') {
                await releaseSecond.future;
                return http.Response(
                  '{"error":"AUTHENTICATION_REQUIRED"}',
                  401,
                );
              }
              if (auth == 'Bearer expired') {
                return http.Response(
                  '{"error":"AUTHENTICATION_REQUIRED"}',
                  401,
                );
              }
              if (request.url.path == '/v1/first') {
                firstFinished = true;
              }
              return http.Response('{"path":"${request.url.path}"}', 200);
            }),
          )
          ..accessToken = 'expired'
          ..onUnauthorized = () async {
            refreshes++;
            return 'renewed';
          };

    final firstFuture = api.get('/v1/first');
    final secondFuture = api.get('/v1/second');
    expect(await firstFuture, {'path': '/v1/first'});
    expect(firstFinished, isTrue);
    expect(api.accessToken, 'renewed');

    releaseSecond.complete();
    expect(await secondFuture, {'path': '/v1/second'});
    expect(refreshes, 1);
    expect(authorizations, contains('/v1/second:Bearer renewed'));
  });

  test('coalesces parallel 401 refreshes into a single refresh call', () async {
    final finishRefresh = Completer<String?>();
    var refreshes = 0;
    final api =
        ApiClient(
            baseUrl: 'http://example.test',
            client: MockClient((request) async {
              if (request.headers['Authorization'] == 'Bearer expired') {
                return http.Response(
                  '{"error":"AUTHENTICATION_REQUIRED"}',
                  401,
                );
              }
              return http.Response('{"ok":"${request.url.path}"}', 200);
            }),
          )
          ..accessToken = 'expired'
          ..onUnauthorized = () {
            refreshes++;
            return finishRefresh.future;
          };

    final both = Future.wait([api.get('/v1/a'), api.get('/v1/b')]);
    await Future<void>.delayed(Duration.zero);
    expect(refreshes, 1);
    finishRefresh.complete('renewed');
    expect(await both, [
      {'ok': '/v1/a'},
      {'ok': '/v1/b'},
    ]);
    expect(refreshes, 1);
  });

  test(
    'does not replay an in-flight 401 after logout or account switch',
    () async {
      final releaseRequest = Completer<void>();
      var refreshes = 0;
      final authorizations = <String>[];
      final api =
          ApiClient(
              baseUrl: 'http://example.test',
              client: MockClient((request) async {
                authorizations.add(request.headers['Authorization'] ?? '');
                await releaseRequest.future;
                return http.Response(
                  '{"error":"AUTHENTICATION_REQUIRED"}',
                  401,
                );
              }),
            )
            ..accessToken = 'token-a'
            ..onUnauthorized = () async {
              refreshes++;
              return 'should-not-run';
            };

      final inflight = api.get('/v1/account/me');
      await Future<void>.delayed(Duration.zero);
      api.accessToken = null;
      api.accessToken = 'token-b';
      releaseRequest.complete();

      await expectLater(inflight, throwsA(isA<ApiException>()));
      expect(refreshes, 0);
      expect(authorizations, ['Bearer token-a']);
    },
  );
}
