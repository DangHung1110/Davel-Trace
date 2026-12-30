import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'auth_session_store.dart';

class SecureAuthSessionStore implements AuthSessionStore {
  const SecureAuthSessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'davel_trace_refresh_token';
  final FlutterSecureStorage _storage;

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } catch (_) {
      // Ignore Keystore/storage errors when clearing a stale session.
    }
  }

  @override
  Future<String?> readRefreshToken() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      // Corrupted Keystore entry after reinstall/lockscreen change should never
      // leave the app stuck on the splash screen.
      await clear();
      return null;
    }
  }

  @override
  Future<void> writeRefreshToken(String value) =>
      _storage.write(key: _key, value: value);
}
