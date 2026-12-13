import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';

/// Serves only bundled map assets to the native map WebView on loopback.
class LocalMapServer {
  LocalMapServer._(this._server, this._bundle)
    : _prefix = List.generate(
        24,
        (_) => _random.nextInt(16).toRadixString(16),
      ).join();

  static final _random = Random.secure();
  static final _rangePattern = RegExp(r'^bytes=(\d+)-(\d*)$');
  static final _assets = {
    'map_embed.html': ('web/map_embed.html', ContentType.html),
    'data/danang.pmtiles': (
      'web/data/danang.pmtiles',
      ContentType('application', 'vnd.pmtiles'),
    ),
    for (final weight in ['Regular', 'SemiBold'])
      'assets/assets/fonts/BeVietnamPro-$weight.ttf': (
        'assets/fonts/BeVietnamPro-$weight.ttf',
        ContentType('font', 'ttf'),
      ),
  };

  final HttpServer _server;
  final AssetBundle _bundle;
  final String _prefix;
  Future<ByteData>? _tiles;

  Uri get rendererUri => Uri(
    scheme: 'http',
    host: InternetAddress.loopbackIPv4.address,
    port: _server.port,
    path: '/$_prefix/map_embed.html',
  );

  static Future<LocalMapServer> start({AssetBundle? bundle}) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final local = LocalMapServer._(server, bundle ?? rootBundle);
    server.listen(local._serve);
    return local;
  }

  Future<void> close() async {
    await _server.close(force: true);
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    try {
      final path = request.uri.path;
      final prefix = '/$_prefix/';
      final asset = path.startsWith(prefix)
          ? _assets[path.substring(prefix.length)]
          : null;
      if (asset == null) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
        return;
      }

      final (key, type) = asset;
      final isArchive = key == 'web/data/danang.pmtiles';
      final data = isArchive
          ? await (_tiles ??= _bundle.load(key))
          : await _bundle.load(key);
      response.headers.contentType = type;
      response.headers.set('X-Content-Type-Options', 'nosniff');
      if (isArchive) response.headers.set('Accept-Ranges', 'bytes');
      if (type == ContentType.html) {
        response.headers.set(
          'Content-Security-Policy',
          "default-src 'none'; script-src 'unsafe-inline' https://unpkg.com; "
              "style-src 'unsafe-inline' https://unpkg.com; font-src 'self'; "
              "connect-src 'self' https://protomaps.github.io; "
              "img-src 'self' data: blob: https://protomaps.github.io; "
              "worker-src blob:; child-src blob:; "
              "frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
        );
      }
      var start = 0;
      var end = data.lengthInBytes - 1;
      final range = isArchive ? request.headers.value('range') : null;
      if (range != null) {
        final match = _rangePattern.firstMatch(range);
        final low = int.tryParse(match?.group(1) ?? '');
        final high = int.tryParse(match?.group(2) ?? '') ?? end;
        if (low == null || low > high || low > end) {
          response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
          response.headers.set(
            'Content-Range',
            'bytes */${data.lengthInBytes}',
          );
          return;
        }
        start = low;
        end = min(high, end);
        response.statusCode = HttpStatus.partialContent;
        response.headers.set(
          'Content-Range',
          'bytes $start-$end/${data.lengthInBytes}',
        );
      }

      response.contentLength = end - start + 1;
      if (request.method == 'GET') {
        response.add(
          data.buffer.asUint8List(
            data.offsetInBytes + start,
            response.contentLength,
          ),
        );
      }
    } on FlutterError {
      response.statusCode = HttpStatus.notFound;
    } finally {
      await response.close();
    }
  }
}
