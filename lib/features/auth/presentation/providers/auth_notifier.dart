import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharchaabook/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:kharchaabook/features/auth/data/datasources/secure_session_storage.dart';
import 'package:kharchaabook/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:kharchaabook/features/auth/domain/entities/auth_challenge.dart';
import 'package:kharchaabook/features/auth/domain/repositories/auth_repository.dart';
import 'package:kharchaabook/features/auth/presentation/providers/auth_state.dart';

final secureSessionStorageProvider = Provider<SecureSessionStorage>(
  (ref) => SecureSessionStorage(),
);

final authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>(
  (ref) => AuthRemoteDataSource(),
);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(
    remote: ref.watch(authRemoteDataSourceProvider),
    storage: ref.watch(secureSessionStorageProvider),
  );
});

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future.microtask(checkSessionOnStartup);
    return const AuthState(status: AuthStatus.initializing);
  }

  Future<void> checkSessionOnStartup() async {
    final repo = ref.read(authRepositoryProvider);
    final rememberedEmail = await repo.getRememberedEmail();

    try {
      final result = await repo.checkSessionStatus();
      switch (result.outcome) {
        case SessionCheckOutcome.authenticated:
          state = AuthState(
            status: AuthStatus.authenticated,
            user: result.user,
            rememberedEmail: rememberedEmail,
          );
        case SessionCheckOutcome.pendingOtpVerification:
          // Restore persisted Stage 2 challenge + countdown (never bypasses OTP)
          state = AuthState(
            status: AuthStatus.emailVerificationPending,
            otpChallenge: result.pendingChallenge,
            rememberedEmail: rememberedEmail,
          );
        case SessionCheckOutcome.sessionExpired:
          state = AuthState(
            status: AuthStatus.sessionExpired,
            errorMessage:
                result.message ??
                'Your session has expired. Please sign in again.',
            rememberedEmail: rememberedEmail,
          );
        case SessionCheckOutcome.unauthenticated:
          state = AuthState(
            status: AuthStatus.unauthenticated,
            rememberedEmail: rememberedEmail,
          );
      }
    } on AuthException catch (e) {
      state = AuthState(
        status: AuthStatus.error,
        errorMessage: e.message,
        rememberedEmail: rememberedEmail,
      );
    } catch (_) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        rememberedEmail: rememberedEmail,
      );
    }
  }

  // ===========================================================================
  // STAGE 1: Send Registration OTP (Full Name + Email ONLY)
  // ===========================================================================
  Future<bool> requestRegistrationOtp({
    required String fullName,
    required String email,
  }) async {
    if (state.isBusy) return false;
    state = state.copyWith(
      status: AuthStatus.registrationPending,
      isBusy: true,
      clearError: true,
      clearInfo: true,
      clearVerifiedRegistration: true,
    );

    try {
      final challenge = await ref
          .read(authRepositoryProvider)
          .requestRegistrationOtp(fullName: fullName, email: email);
      state = state.copyWith(
        status: AuthStatus.emailVerificationPending,
        isBusy: false,
        otpChallenge: challenge,
        infoMessage:
            'A 6-digit verification code has been sent to ${challenge.maskedEmail}.',
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isBusy: false,
        errorMessage: e.message,
      );
      return false;
    }
  }

  // ===========================================================================
  // STAGE 2A: Verify Registration OTP -> Unlock Stage 3 with backend token
  // ===========================================================================
  Future<bool> verifyRegistrationOtp(String otp) async {
    final challenge = state.otpChallenge;
    if (challenge == null || state.isBusy) return false;

    state = state.copyWith(isBusy: true, clearError: true, clearInfo: true);
    try {
      final verified = await ref
          .read(authRepositoryProvider)
          .verifyRegistrationOtp(email: challenge.email, otp: otp);
      state = state.copyWith(
        status: AuthStatus.passwordCreationPending,
        isBusy: false,
        clearOtpChallenge: true,
        verifiedRegistration: verified,
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.message);
      return false;
    }
  }

  // ===========================================================================
  // STAGE 2B: Resend OTP (enforces 60s cooldown on frontend & backend)
  // ===========================================================================
  Future<bool> resendOtp({required OtpPurpose purpose}) async {
    final challenge = state.otpChallenge;
    if (challenge == null || state.isBusy) return false;
    if (challenge.remainingCooldownSeconds() > 0) return false;

    state = state.copyWith(isBusy: true, clearError: true, clearInfo: true);
    try {
      final updated = await ref
          .read(authRepositoryProvider)
          .resendOtp(email: challenge.email, purpose: purpose);
      state = state.copyWith(
        isBusy: false,
        otpChallenge: updated,
        infoMessage: 'A new 6-digit verification code has been sent.',
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.message);
      return false;
    }
  }

  // ===========================================================================
  // STAGE 2C: Change Email Address (invalidates pending OTP & tokens)
  // ===========================================================================
  Future<void> changeRegistrationEmail() async {
    final email =
        state.otpChallenge?.email ?? state.verifiedRegistration?.verifiedEmail;
    if (email != null) {
      await ref
          .read(authRepositoryProvider)
          .cancelPendingRegistration(email: email);
    }
    state = state.copyWith(
      status: AuthStatus.unauthenticated,
      isBusy: false,
      clearOtpChallenge: true,
      clearVerifiedRegistration: true,
      clearError: true,
      clearInfo: true,
    );
  }

  // ===========================================================================
  // STAGE 3: Create Password & Finalize Verified Account
  // ===========================================================================
  Future<bool> completeRegistration({
    required String password,
    required bool acceptedTerms,
    required bool acceptedPrivacy,
  }) async {
    final verified = state.verifiedRegistration;
    if (verified == null || verified.isExpired || state.isBusy) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        clearVerifiedRegistration: true,
        errorMessage:
            'Your email verification session has expired. Please verify your email again.',
      );
      return false;
    }

    state = state.copyWith(isBusy: true, clearError: true, clearInfo: true);
    try {
      final result = await ref
          .read(authRepositoryProvider)
          .completeRegistration(
            registrationToken: verified.registrationToken,
            email: verified.verifiedEmail,
            password: password,
            acceptedTerms: acceptedTerms,
            acceptedPrivacy: acceptedPrivacy,
          );
      state = AuthState(
        status: AuthStatus.unauthenticated,
        infoMessage: result.message,
        rememberedEmail: result.user.email,
      );
      return true;
    } on AuthException catch (e) {
      if (e.code == 'INVALID_REGISTRATION_TOKEN' ||
          e.code == 'EMAIL_MISMATCH') {
        state = state.copyWith(
          status: AuthStatus.unauthenticated,
          isBusy: false,
          clearVerifiedRegistration: true,
          errorMessage: e.message,
        );
      } else {
        state = state.copyWith(isBusy: false, errorMessage: e.message);
      }
      return false;
    }
  }

  // ===========================================================================
  // SIGN IN, LOGOUT & PASSWORD RECOVERY
  // ===========================================================================
  Future<bool> login({
    required String email,
    required String password,
    required bool rememberMe,
  }) async {
    if (state.isBusy) return false;
    state = state.copyWith(
      status: AuthStatus.authenticating,
      isBusy: true,
      clearError: true,
      clearInfo: true,
    );

    try {
      final user = await ref
          .read(authRepositoryProvider)
          .login(email: email, password: password, rememberMe: rememberMe);
      state = AuthState(
        status: AuthStatus.authenticated,
        user: user,
        rememberedEmail: rememberMe ? user.email : null,
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isBusy: false,
        errorMessage: e.message,
      );
      return false;
    }
  }

  Future<bool> requestPasswordReset(String email) async {
    if (state.isBusy) return false;
    state = state.copyWith(
      status: AuthStatus.passwordResetPending,
      isBusy: true,
      clearError: true,
      clearInfo: true,
      clearResetToken: true,
    );

    try {
      final challenge = await ref
          .read(authRepositoryProvider)
          .requestPasswordReset(email: email);
      state = state.copyWith(
        status: AuthStatus.passwordResetPending,
        isBusy: false,
        otpChallenge: challenge,
        infoMessage: challenge.infoMessage,
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isBusy: false,
        errorMessage: e.message,
      );
      return false;
    }
  }

  Future<bool> verifyPasswordResetOtp(String otp) async {
    final challenge = state.otpChallenge;
    if (challenge == null || state.isBusy) return false;

    state = state.copyWith(isBusy: true, clearError: true, clearInfo: true);
    try {
      final token = await ref
          .read(authRepositoryProvider)
          .verifyPasswordResetOtp(email: challenge.email, otp: otp);
      state = state.copyWith(
        status: AuthStatus.passwordResetPending,
        isBusy: false,
        passwordResetToken: token,
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.message);
      return false;
    }
  }

  Future<bool> confirmPasswordReset(String newPassword) async {
    final token = state.passwordResetToken;
    if (token == null || state.isBusy) return false;

    state = state.copyWith(isBusy: true, clearError: true, clearInfo: true);
    try {
      final msg = await ref
          .read(authRepositoryProvider)
          .confirmPasswordReset(resetToken: token, newPassword: newPassword);
      state = AuthState(
        status: AuthStatus.unauthenticated,
        infoMessage: msg,
        rememberedEmail: state.rememberedEmail,
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.message);
      return false;
    }
  }

  Future<void> logout() async {
    if (state.isBusy) return;
    state = state.copyWith(isBusy: true, clearError: true);
    await ref.read(authRepositoryProvider).logout();
    final remembered = await ref
        .read(authRepositoryProvider)
        .getRememberedEmail();
    state = AuthState(
      status: AuthStatus.unauthenticated,
      rememberedEmail: remembered,
      infoMessage: 'You have been signed out securely.',
    );
  }

  /// Permanently deletes the signed-in user's account after verifying password.
  /// Returns `null` on success, or an error message string to display inline.
  Future<String?> deleteAccount(String password) async {
    final storage = ref.read(secureSessionStorageProvider);
    final remote = ref.read(authRemoteDataSourceProvider);

    var accessToken = await storage.getAccessToken();
    if (accessToken == null || accessToken.isEmpty) {
      return 'Your session has expired. Please sign in again.';
    }

    Future<String> attempt(String token) {
      return remote.deleteAccount(accessToken: token, password: password);
    }

    try {
      String message;
      try {
        message = await attempt(accessToken);
      } on AuthException catch (e) {
        if (e.code == 'SESSION_EXPIRED' || e.code == 'UNAUTHORIZED') {
          final refreshToken = await storage.getRefreshToken();
          if (refreshToken == null || refreshToken.isEmpty) rethrow;
          final refreshed = await remote.refresh(refreshToken: refreshToken);
          accessToken = refreshed.accessToken;
          message = await attempt(accessToken);
        } else {
          rethrow;
        }
      }

      await storage.clearSessionTokens();
      state = AuthState(
        status: AuthStatus.unauthenticated,
        infoMessage: message,
      );
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Unable to delete account right now. Please try again.';
    }
  }

  void clearMessages() {
    state = state.copyWith(clearError: true, clearInfo: true);
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
