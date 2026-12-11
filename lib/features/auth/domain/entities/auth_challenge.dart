enum OtpPurpose {
  registration,
  passwordReset;

  String get apiValue => switch (this) {
    OtpPurpose.registration => 'registration',
    OtpPurpose.passwordReset => 'password_reset',
  };
}

class OtpChallengeMeta {
  const OtpChallengeMeta({
    required this.email,
    required this.maskedEmail,
    required this.expiresInSeconds,
    required this.resendCooldownSeconds,
    required this.expiresAt,
    required this.resendAvailableAt,
    this.fullName,
    this.infoMessage,
  });

  final String email;
  final String maskedEmail;
  final int expiresInSeconds;
  final int resendCooldownSeconds;
  final DateTime expiresAt;
  final DateTime resendAvailableAt;
  final String? fullName;
  final String? infoMessage;

  int remainingCooldownSeconds([DateTime? now]) {
    final diffMs = resendAvailableAt
        .difference(now ?? DateTime.now())
        .inMilliseconds;
    return diffMs > 0 ? (diffMs / 1000).ceil() : 0;
  }

  int remainingExpirySeconds([DateTime? now]) {
    final diffMs = expiresAt.difference(now ?? DateTime.now()).inMilliseconds;
    return diffMs > 0 ? (diffMs / 1000).ceil() : 0;
  }

  Map<String, dynamic> toJson() => {
    'email': email,
    'maskedEmail': maskedEmail,
    'expiresInSeconds': expiresInSeconds,
    'resendCooldownSeconds': resendCooldownSeconds,
    'expiresAt': expiresAt.toIso8601String(),
    'resendAvailableAt': resendAvailableAt.toIso8601String(),
    if (fullName != null) 'fullName': fullName,
  };

  factory OtpChallengeMeta.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final expiresIn = (json['expiresInSeconds'] as num?)?.toInt() ?? 300;
    final cooldown = (json['resendCooldownSeconds'] as num?)?.toInt() ?? 60;
    final expiresAt = json['expiresAt'] is String
        ? DateTime.parse(json['expiresAt'] as String)
        : now.add(Duration(seconds: expiresIn));
    final resendAvailableAt = json['resendAvailableAt'] is String
        ? DateTime.parse(json['resendAvailableAt'] as String)
        : now.add(Duration(seconds: cooldown));

    return OtpChallengeMeta(
      email: (json['email'] as String).trim().toLowerCase(),
      maskedEmail: json['maskedEmail'] as String,
      expiresInSeconds: expiresIn,
      resendCooldownSeconds: cooldown,
      expiresAt: expiresAt,
      resendAvailableAt: resendAvailableAt,
      fullName: json['fullName'] as String?,
      infoMessage: json['message'] as String?,
    );
  }
}

/// Short-lived, single-use, email-bound session issued strictly by the backend
/// AFTER Stage 2 Email OTP verification succeeds.
class VerifiedRegistrationSession {
  const VerifiedRegistrationSession({
    required this.registrationToken,
    required this.verifiedEmail,
    required this.fullName,
    required this.expiresAt,
  });

  final String registrationToken;
  final String verifiedEmail;
  final String fullName;
  final DateTime expiresAt;

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

class AuthException implements Exception {
  const AuthException({
    required this.code,
    required this.message,
    this.details = const {},
  });

  final String code;
  final String message;
  final Map<String, dynamic> details;

  @override
  String toString() => message;
}
