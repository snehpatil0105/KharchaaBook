import 'package:kharchaabook/features/auth/domain/entities/auth_challenge.dart';
import 'package:kharchaabook/features/auth/domain/entities/auth_user.dart';

/// Centralized authentication lifecycle states for the 3-stage mandatory
/// registration flow, login, session management, and password recovery.
enum AuthStatus {
  initializing,
  unauthenticated,
  authenticating,
  registrationPending,
  emailVerificationPending,
  passwordCreationPending,
  authenticated,
  sessionExpired,
  passwordResetPending,
  error,
}

class AuthState {
  const AuthState({
    this.status = AuthStatus.initializing,
    this.user,
    this.isBusy = false,
    this.otpChallenge,
    this.verifiedRegistration,
    this.passwordResetToken,
    this.errorMessage,
    this.infoMessage,
    this.rememberedEmail,
  });

  final AuthStatus status;
  final AuthUser? user;
  final bool isBusy;
  final OtpChallengeMeta? otpChallenge;
  final VerifiedRegistrationSession? verifiedRegistration;
  final String? passwordResetToken;
  final String? errorMessage;
  final String? infoMessage;
  final String? rememberedEmail;

  bool get isAuthenticated =>
      status == AuthStatus.authenticated && user != null && user!.emailVerified;

  bool get hasValidRegistrationSession =>
      verifiedRegistration != null && !verifiedRegistration!.isExpired;

  AuthState copyWith({
    AuthStatus? status,
    AuthUser? user,
    bool clearUser = false,
    bool? isBusy,
    OtpChallengeMeta? otpChallenge,
    bool clearOtpChallenge = false,
    VerifiedRegistrationSession? verifiedRegistration,
    bool clearVerifiedRegistration = false,
    String? passwordResetToken,
    bool clearResetToken = false,
    String? errorMessage,
    bool clearError = false,
    String? infoMessage,
    bool clearInfo = false,
    String? rememberedEmail,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      isBusy: isBusy ?? this.isBusy,
      otpChallenge: clearOtpChallenge
          ? null
          : (otpChallenge ?? this.otpChallenge),
      verifiedRegistration: clearVerifiedRegistration
          ? null
          : (verifiedRegistration ?? this.verifiedRegistration),
      passwordResetToken: clearResetToken
          ? null
          : (passwordResetToken ?? this.passwordResetToken),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      infoMessage: clearInfo ? null : (infoMessage ?? this.infoMessage),
      rememberedEmail: rememberedEmail ?? this.rememberedEmail,
    );
  }
}
