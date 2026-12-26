import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../../../core/config/api_config.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/networking/api_client.dart';
import '../domain/models.dart';

bool get supportsGoogleSignIn =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

Future<AuthTokens> signInWithGoogle({
  String? authorizationOrigin,
  String? mobileRedirectUri,
}) async {
  if (!supportsGoogleSignIn) {
    throw const ApiException(
      'GOOGLE_PLATFORM_UNSUPPORTED',
      'Đăng nhập Google hiện hỗ trợ trên web, Android và iOS.',
    );
  }
  final callbackRaw = (mobileRedirectUri ?? ApiConfig.mobileGoogleRedirectUri)
      .trim();
  final callbackUri = Uri.parse(callbackRaw);
  final apiOrigin = Uri.parse(authorizationOrigin ?? ApiConfig.baseUrl).origin;
  final start = Uri.parse('$apiOrigin/v1/auth/google/start').replace(
    queryParameters: {
      'origin': callbackUri.toString(),
      'terms_accepted': 'true',
    },
  );

  late final String resultUrl;
  try {
    resultUrl =
        await FlutterWebAuth2.authenticate(
          url: start.toString(),
          callbackUrlScheme: callbackUri.scheme,
        ).timeout(
          const Duration(minutes: 5),
          onTimeout: () => throw const ApiException(
            'GOOGLE_TIMEOUT',
            'Đăng nhập Google đã hết thời gian. Hãy thử lại.',
          ),
        );
  } on ApiException {
    rethrow;
  } on PlatformException catch (error) {
    final code = error.code.toUpperCase();
    if (code.contains('CANCEL')) {
      throw const ApiException(
        'GOOGLE_CANCELLED',
        'Bạn đã hủy đăng nhập Google.',
      );
    }
    throw const ApiException(
      'GOOGLE_LOGIN_FAILED',
      'Không mở được trình duyệt đăng nhập Google. Hãy thử lại.',
    );
  } catch (_) {
    throw const ApiException(
      'GOOGLE_CANCELLED',
      'Đăng nhập Google chưa hoàn tất. Hãy thử lại.',
    );
  }

  final returned = Uri.parse(resultUrl);
  final errorCode = returned.queryParameters['error'];
  if (errorCode != null && errorCode.isNotEmpty) {
    throw ApiException(
      errorCode,
      returned.queryParameters['message'] ?? 'Không đăng nhập được Google.',
    );
  }
  final handoff = returned.queryParameters['handoff'];
  if (handoff == null || handoff.length < 32) {
    throw const ApiException(
      'GOOGLE_LOGIN_INVALID',
      'Phiên đăng nhập Google không hợp lệ. Hãy thử lại.',
    );
  }

  final payload = await ApiClient().post(
    '/v1/auth/google/exchange',
    body: {'handoff': handoff},
    headers: {'Origin': callbackUri.toString()},
  ) as Map<String, dynamic>;
  return AuthTokens.fromJson(payload);
}
