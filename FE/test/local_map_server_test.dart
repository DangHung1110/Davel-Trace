import 'dart:convert';
import 'dart:io';

import 'package:davel_trace/features/map/data/local_map_server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'local renderer serves the bundled archive through byte ranges',
    () async {
      final server = await LocalMapServer.start();
      addTearDown(server.close);
      final client = HttpOverrides.runWithHttpOverrides(
        HttpClient.new,
        _LocalHttpOverrides(),
      );
      addTearDown(() => client.close(force: true));

      final renderer = await (await client.getUrl(server.rendererUri)).close();
      expect(server.rendererUri.host, '127.0.0.1');
      expect(renderer.statusCode, HttpStatus.ok);
      expect(
        renderer.headers.value('content-security-policy'),
        contains("frame-ancestors 'none'"),
      );
      expect(
        await utf8.decoder.bind(renderer).join(),
        contains('davelMapCommand'),
      );

      final archive = server.rendererUri.resolve('data/danang.pmtiles');
      final request = await client.getUrl(archive);
      request.headers.set('range', 'bytes=0-6');
      final tileHeader = await request.close();
      expect(tileHeader.statusCode, HttpStatus.partialContent);
      expect(tileHeader.headers.value('accept-ranges'), 'bytes');
      expect(
        tileHeader.headers.value('content-range'),
        startsWith('bytes 0-6/'),
      );
      expect(await utf8.decoder.bind(tileHeader).join(), 'PMTiles');

      final outOfBounds = await client.getUrl(archive);
      outOfBounds.headers.set('range', 'bytes=999999999-1000000000');
      final invalidRange = await outOfBounds.close();
      expect(invalidRange.statusCode, HttpStatus.requestedRangeNotSatisfiable);
      await invalidRange.drain<void>();

      final font = await (await client.headUrl(
        server.rendererUri.resolve(
          'assets/assets/fonts/BeVietnamPro-Regular.ttf',
        ),
      )).close();
      expect(font.statusCode, HttpStatus.ok);
      expect(font.headers.contentType?.mimeType, 'font/ttf');
      await font.drain<void>();

      final wrongPrefix = await (await client.getUrl(
        server.rendererUri.resolve('/data/danang.pmtiles'),
      )).close();
      expect(wrongPrefix.statusCode, HttpStatus.notFound);
      await wrongPrefix.drain<void>();
    },
  );
}

class _LocalHttpOverrides extends HttpOverrides {}
