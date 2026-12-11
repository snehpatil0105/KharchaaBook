import 'package:kharchaabook/features/auth/domain/entities/auth_challenge.dart';
import 'package:kharchaabook/features/auth/domain/entities/auth_user.dart';

enum SessionCheckOutcome {
  authenticated,
  unauthenticated,
  sessionExpired,
  pendingOtpVerification,
}

class SessionCheckResult {
  const SessionCheckResult({
    required this.outcome,
    this.user,
    this.pendingChallenge,
    this.message,
  });

  final SessionCheckOutcome outcome;
  final AuthUser? user;
  final OtpChallengeMeta? pendingChallenge;
  final String? message;
}

abstract class AuthRepository {
  Future<SessionCheckResult> checkSessionStatus();

  /// Stage 1: Validate Full Name & Email, dispatch real 6-digit OTP via backend.
  Future<OtpChallengeMeta> requestRegistrationOtp({
    required String fullName,
    required String email,
  });

  /// Stage 2A: Resend OTP respecting 60-second cooldown on server & client.
  Future<OtpChallengeMeta> resendOtp({
    required String email,
    required OtpPurpose purpose,
  });

  /// Stage 2B: Verify 6-digit OTP -> receive single-use email-bound token.
  Future<VerifiedRegistrationSession> verifyRegistrationOtp({
    required String email,
    required String otp,
  });

  /// Stage 2C: Invalidate pending verification when user changes email address.
  Future<void> cancelPendingRegistration({required String email});

  /// Stage 3: Finalize account with verified registrationToken + password.
  Future<({AuthUser user, String message})> completeRegistration({
    required String registrationToken,
    required String email,
    required String password,
    required bool acceptedTerms,
    required bool acceptedPrivacy,
  });

  Future<AuthUser> login({
    required String email,
    required String password,
    required bool rememberMe,
  });

  Future<void> logout();

  Future<OtpChallengeMeta> requestPasswordReset({required String email});

  Future<String> verifyPasswordResetOtp({
    required String email,
    required String otp,
  });

  Future<String> confirmPasswordReset({
    required String resetToken,
    required String newPassword,
  });

  Future<String?> getRememberedEmail();
}
