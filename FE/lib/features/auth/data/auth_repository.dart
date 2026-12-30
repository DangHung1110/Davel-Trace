import '../domain/models.dart';

abstract interface class AuthRepository {
  Future<Map<String, dynamic>> capabilities();
  Future<String> register(String email, String password);
  Future<void> resendVerification(String email);
  Future<void> verify(String token);
  Future<AuthTokens> login(String email, String password);
  Future<AuthTokens> refresh(String refreshToken);
  Future<void> requestRecovery(String email);
  Future<void> requestDeletionCancel(String email);
  Future<void> confirmDeletionCancel(String token);
  Future<void> resetPassword(String token, String password);
  Future<void> changePassword(String currentPassword, String newPassword);
  Future<String> developmentToken(String email, String purpose);
  Future<AccountSummary> me();
  Future<List<IdentitySession>> sessions();
  Future<void> logout();
  Future<void> revokeSession(String id);
  Future<void> revokeOtherSessions();
  Future<Map<String, dynamic>> createExport(String password);
  Future<void> deleteAccount(String password);
  void setAccessToken(String? value);
  void setRefreshHandler(Future<String?> Function()? handler);
}
