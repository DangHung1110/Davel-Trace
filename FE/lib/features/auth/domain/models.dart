class AccountSummary {
  const AccountSummary({
    required this.id,
    required this.email,
    required this.status,
    required this.roles,
    this.activeSessionCount = 0,
    this.googleLinked = false,
  });

  factory AccountSummary.fromJson(Map<String, dynamic> json) => AccountSummary(
    id: json['account_id'] as String,
    email: json['email'] as String,
    status: json['status'] as String,
    roles: (json['roles'] as List<dynamic>? ?? const []).cast<String>(),
    activeSessionCount: json['active_session_count'] as int? ?? 0,
    googleLinked: json['google_linked'] == true,
  );

  final String id;
  final String email;
  final String status;
  final List<String> roles;
  final int activeSessionCount;
  final bool googleLinked;
}

class AuthTokens {
  const AuthTokens({
    required this.account,
    required this.accessToken,
    required this.refreshToken,
  });

  factory AuthTokens.fromJson(Map<String, dynamic> json) => AuthTokens(
    account: AccountSummary.fromJson(json['account'] as Map<String, dynamic>),
    accessToken: json['access_token'] as String,
    refreshToken: json['refresh_token'] as String,
  );

  final AccountSummary account;
  final String accessToken;
  final String refreshToken;
}

class IdentitySession {
  const IdentitySession({
    required this.id,
    required this.deviceLabel,
    required this.current,
    this.deviceName,
    this.ipAddress,
    this.clientKind = '',
    this.createdAt,
    this.lastSeenAt,
  });

  factory IdentitySession.fromJson(Map<String, dynamic> json) =>
      IdentitySession(
        id: json['session_id'] as String,
        deviceLabel: json['device_label'] as String? ?? 'Thiết bị không tên',
        deviceName: json['device_name'] as String?,
        ipAddress: json['ip_address'] as String?,
        clientKind: json['client_kind'] as String? ?? '',
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
        lastSeenAt: DateTime.tryParse(json['last_seen_at'] as String? ?? ''),
        current: json['current'] as bool? ?? false,
      );

  static const _ipMarker = ' · IP ';

  final String id;
  final String deviceLabel;
  final String? deviceName;
  final String? ipAddress;
  final String clientKind;
  final DateTime? createdAt;
  final DateTime? lastSeenAt;
  final bool current;

  String get displayTitle {
    final explicit = deviceName?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final idx = deviceLabel.lastIndexOf(_ipMarker);
    if (idx > 0) return deviceLabel.substring(0, idx).trim();
    return deviceLabel.trim().isEmpty
        ? 'Thiết bị không tên'
        : deviceLabel.trim();
  }

  String? get resolvedIp {
    final explicit = ipAddress?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final idx = deviceLabel.lastIndexOf(_ipMarker);
    if (idx >= 0) {
      final parsed = deviceLabel.substring(idx + _ipMarker.length).trim();
      if (parsed.isNotEmpty) return parsed;
    }
    return null;
  }

  String? formatLastSeen([DateTime? now]) {
    final stamp = (lastSeenAt ?? createdAt)?.toLocal();
    if (stamp == null) return null;
    final ref = (now ?? DateTime.now()).toLocal();
    final diff = ref.difference(stamp);
    if (!diff.isNegative && diff.inMinutes < 2) return 'Vừa hoạt động';
    if (!diff.isNegative && diff.inMinutes < 60) {
      return '${diff.inMinutes} phút trước';
    }
    if (!diff.isNegative && diff.inHours < 24 && stamp.day == ref.day) {
      return '${diff.inHours} giờ trước';
    }
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(stamp.day)}/${two(stamp.month)} · ${two(stamp.hour)}:${two(stamp.minute)}';
  }
}
