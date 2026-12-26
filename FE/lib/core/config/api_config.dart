import 'package:flutter/foundation.dart';

abstract final class ApiConfig {
  static const _configuredBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );
  static const appMode = String.fromEnvironment(
    'APP_MODE',
    defaultValue: 'demo',
  );
  static const mobileGoogleRedirectUri = String.fromEnvironment(
    'MOBILE_GOOGLE_REDIRECT_URI',
    defaultValue: 'daveltrace://auth/google',
  );

  static String get baseUrl {
    final configured = _configuredBaseUrl.trim();
    if (configured.isNotEmpty) {
      return configured.endsWith('/')
          ? configured.substring(0, configured.length - 1)
          : configured;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  static Uri webSocketUri(String path, {String? base}) {
    final origin = Uri.parse(base ?? baseUrl);
    final scheme = origin.scheme == 'https' ? 'wss' : 'ws';
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return origin.replace(
      scheme: scheme,
      path: '${origin.path == '/' ? '' : origin.path}$normalizedPath',
      query: null,
      fragment: null,
    );
  }

  static bool get isDemo => appMode == 'demo' || appMode == 'test';
}
