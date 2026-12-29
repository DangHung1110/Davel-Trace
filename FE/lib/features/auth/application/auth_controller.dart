import 'package:flutter/foundation.dart';

import '../../../core/auth/auth_session_store.dart';
import '../../../core/auth/secure_auth_session_store.dart';
import '../../../core/errors/api_exception.dart';
import '../data/auth_repository.dart';
import '../data/http_auth_repository.dart';
import '../data/google_sign_in.dart' as google;
import '../domain/models.dart';

enum AuthStatus {
  initializing,
  signedOut,
  verificationRequired,
  authenticated,
  demo,
}

class AuthController extends ChangeNotifier {
  AuthController({
    AuthRepository? repository,
    AuthSessionStore? sessionStore,
    Future<AuthTokens> Function()? googleSignIn,
  }) : repository = repository ?? HttpAuthRepository(),
       sessionStore = sessionStore ?? const SecureAuthSessionStore(),
       _googleSignIn = googleSignIn,
       _googlePlatformAvailable =
           googleSignIn != null || google.supportsGoogleSignIn;

  final AuthRepository repository;
  final AuthSessionStore sessionStore;
  final Future<AuthTokens> Function()? _googleSignIn;
  final bool _googlePlatformAvailable;
  bool get googlePlatformAvailable => _googlePlatformAvailable;
  bool googleAvailable = false;
  bool developmentInboxEnabled = false;
  String? googleAuthorizationOrigin;
  String? googleMobileRedirectUri;
  AuthStatus status = AuthStatus.initializing;
  AccountSummary? account;
  String? pendingEmail;
  String? message;
  String? errorMessage;
  bool busy = false;
  Future<String?>? _refreshInFlight;
  Future<void>? _capabilitiesInFlight;
  int _authEpoch = 0;

  bool _isAuthRejection(Object error) =>
      error is ApiException &&
      (error.statusCode == 401 || error.statusCode == 403);

  Future<void> _fetchCapabilities({bool retryTransient = false}) async {
    Future<Map<String, dynamic>> loadCapabilities() async {
      try {
        return await repository.capabilities();
      } on ApiException catch (error) {
        if (retryTransient &&
            (error.statusCode == 502 || error.statusCode == 503)) {
          // Hosted backend (e.g. Render Free) may return a brief 502 while waking up.
          await Future<void>.delayed(const Duration(seconds: 2));
          return await repository.capabilities();
        }
        rethrow;
      }
    }

    try {
      final capabilities = await loadCapabilities();
      googleAvailable =
          _googlePlatformAvailable && capabilities['google_sign_in'] == true;
      googleAuthorizationOrigin =
          capabilities['google_authorization_origin'] as String?;
      googleMobileRedirectUri =
          capabilities['google_mobile_redirect_uri'] as String?;
      developmentInboxEnabled = capabilities['development_inbox'] == true;
    } catch (_) {
      googleAvailable = false;
      developmentInboxEnabled = false;
    }
  }

  /// Re-checks backend auth capabilities (e.g. after a hosted cold start or reconnect).
  Future<void> refreshCapabilities() {
    if (_capabilitiesInFlight != null) return _capabilitiesInFlight!;
    final previousGoogle = googleAvailable;
    final previousInbox = developmentInboxEnabled;
    final previousOrigin = googleAuthorizationOrigin;
    final previousMobileRedirect = googleMobileRedirectUri;
    final task = () async {
      await _fetchCapabilities();
      if (googleAvailable != previousGoogle ||
          developmentInboxEnabled != previousInbox ||
          googleAuthorizationOrigin != previousOrigin ||
          googleMobileRedirectUri != previousMobileRedirect) {
        notifyListeners();
      }
    }();
    _capabilitiesInFlight = task.whenComplete(() => _capabilitiesInFlight = null);
    return _capabilitiesInFlight!;
  }

  Future<void> initialize() async {
    await _fetchCapabilities(retryTransient: true);
    repository.setRefreshHandler(_refreshAfterUnauthorized);
    String? token;
    try {
      token = await sessionStore.readRefreshToken();
    } catch (_) {
      token = null;
    }
    if (token == null) {
      status = AuthStatus.signedOut;
      notifyListeners();
      return;
    }
    final epoch = _authEpoch;
    try {
      final tokens = await repository.refresh(token);
      if (epoch != _authEpoch) return;
      await _accept(tokens);
      notifyListeners();
    } catch (error) {
      if (epoch != _authEpoch) return;
      if (_isAuthRejection(error)) {
        await sessionStore.clear();
      }
      repository.setAccessToken(null);
      status = AuthStatus.signedOut;
      notifyListeners();
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    busy = true;
    errorMessage = null;
    message = null;
    notifyListeners();
    try {
      await action();
    } catch (error) {
      errorMessage = error is ApiException
          ? error.message
          : 'Có lỗi không mong muốn. Hãy thử lại.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _accept(AuthTokens tokens) async {
    repository.setAccessToken(tokens.accessToken);
    await sessionStore.writeRefreshToken(tokens.refreshToken);
    account = tokens.account;
    status = AuthStatus.authenticated;
  }

  Future<String?> _refreshAfterUnauthorized() {
    return _refreshInFlight ??= _rotateSession().whenComplete(() {
      _refreshInFlight = null;
    });
  }

  Future<String?> _rotateSession() async {
    final epoch = _authEpoch;
    final refreshToken = await sessionStore.readRefreshToken();
    if (refreshToken == null) return null;
    try {
      final tokens = await repository.refresh(refreshToken);
      if (epoch != _authEpoch) return null;
      await _accept(tokens);
      return tokens.accessToken;
    } catch (error) {
      if (epoch != _authEpoch) return null;
      if (!_isAuthRejection(error)) {
        return null;
      }
      await sessionStore.clear();
      repository.setAccessToken(null);
      account = null;
      status = AuthStatus.signedOut;
      message = 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.';
      errorMessage = null;
      notifyListeners();
      return null;
    }
  }

  void clearMessages() {
    if (message == null && errorMessage == null) return;
    message = null;
    errorMessage = null;
    notifyListeners();
  }

  void cancelVerification() {
    status = AuthStatus.signedOut;
    message = null;
    errorMessage = null;
    notifyListeners();
  }

  Future<void> register(String email, String password) => _run(() async {
    final delivery = await repository.register(email, password);
    pendingEmail = email.trim().toLowerCase();
    status = AuthStatus.verificationRequired;
    message = developmentInboxEnabled && delivery == 'sent'
        ? 'Tài khoản đã tạo. Bạn có thể lấy mã xác thực bên dưới.'
        : delivery == 'sent'
        ? 'Tài khoản đã tạo. Hãy kiểm tra email để lấy mã xác thực.'
        : 'Tài khoản đã tạo nhưng chưa gửi được email. Hãy thử gửi lại mã.';
  });

  Future<void> resendVerification() => _run(() async {
    if (pendingEmail == null) return;
    await repository.resendVerification(pendingEmail!);
    message = 'Yêu cầu gửi lại đã được tiếp nhận. Hãy kiểm tra email hoặc thử lại sau.';
  });

  Future<void> verify(String token) => _run(() async {
    await repository.verify(token);
    status = AuthStatus.signedOut;
    message = 'Xác thực thành công. Bạn có thể đăng nhập.';
  });

  Future<String?> loadDevelopmentToken(String purpose) async {
    final email = pendingEmail;
    if (email == null) return null;
    try {
      return await repository.developmentToken(email, purpose);
    } catch (error) {
      errorMessage = error is ApiException
          ? error.message
          : 'Không lấy được mã xác thực. Vui lòng kiểm tra email.';
      notifyListeners();
      return null;
    }
  }

  Future<void> login(String email, String password) => _run(() async {
    await _accept(await repository.login(email, password));
  });

  Future<void> loginWithGoogle() => _run(() async {
    await _accept(
      await (_googleSignIn?.call() ??
          google.signInWithGoogle(
            authorizationOrigin: googleAuthorizationOrigin,
            mobileRedirectUri: googleMobileRedirectUri,
          )),
    );
  });

  Future<void> requestRecovery(String email) => _run(() async {
    pendingEmail = email.trim().toLowerCase();
    await repository.requestRecovery(email);
    message = 'Yêu cầu đã được tiếp nhận. Nếu tài khoản hợp lệ, hãy kiểm tra email hoặc thử lại sau.';
  });

  Future<void> resetPassword(String token, String password) => _run(() async {
    await repository.resetPassword(token, password);
    status = AuthStatus.signedOut;
    message = 'Đổi mật khẩu thành công. Hãy đăng nhập lại.';
  });

  Future<void> requestDeletionCancel(String email) => _run(() async {
    pendingEmail = email.trim().toLowerCase();
    await repository.requestDeletionCancel(email);
    message = 'Nếu tài khoản đang chờ xóa, mã khôi phục đã được tạo.';
  });

  Future<void> confirmDeletionCancel(String token) => _run(() async {
    await repository.confirmDeletionCancel(token);
    status = AuthStatus.signedOut;
    message = 'Đã khôi phục tài khoản. Hãy đăng nhập lại.';
  });

  void continueDemo() {
    status = AuthStatus.demo;
    errorMessage = null;
    message = 'Dữ liệu demo trên thiết bị — chưa lưu vào tài khoản.';
    notifyListeners();
  }

  void leaveDemo() {
    status = AuthStatus.signedOut;
    message = null;
    errorMessage = null;
    notifyListeners();
  }

  Future<void> logout() => _run(() async {
    _authEpoch++;
    try {
      await repository.logout();
    } catch (_) {
      // Still sign out locally when offline or when the session already expired.
    } finally {
      await sessionStore.clear();
      repository.setAccessToken(null);
      account = null;
      status = AuthStatus.signedOut;
    }
  });

  Future<bool> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    var ok = false;
    await _run(() async {
      await repository.changePassword(currentPassword, newPassword);
      ok = true;
      message = 'Đã cập nhật mật khẩu thành công.';
    });
    return ok;
  }

  Future<Map<String, dynamic>?> createExport(String password) async {
    Map<String, dynamic>? result;
    await _run(() async => result = await repository.createExport(password));
    return result;
  }

  Future<void> deleteAccount(String password) => _run(() async {
    _authEpoch++;
    await repository.deleteAccount(password);
    await sessionStore.clear();
    repository.setAccessToken(null);
    account = null;
    status = AuthStatus.signedOut;
    message = 'Tài khoản đang chờ xóa trong 30 ngày. Bạn đã được đăng xuất khỏi tất cả thiết bị.';
  });
}
