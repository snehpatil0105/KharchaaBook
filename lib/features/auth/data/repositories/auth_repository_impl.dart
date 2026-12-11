import 'package:kharchaabook/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:kharchaabook/features/auth/data/datasources/secure_session_storage.dart';
import 'package:kharchaabook/features/auth/domain/entities/auth_challenge.dart';
import 'package:kharchaabook/features/auth/domain/entities/auth_user.dart';
import 'package:kharchaabook/features/auth/domain/repositories/auth_repository.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    required AuthRemoteDataSource remote,
    required SecureSessionStorage storage,
  }) : _remote = remote,
       _storage = storage;

  final AuthRemoteDataSource _remote;
  final SecureSessionStorage _storage;

  @override
  Future<SessionCheckResult> checkSessionStatus() async {
    final accessToken = await _storage.getAccessToken();
    final refreshToken = await _storage.getRefreshToken();
    final pendingChallenge = await _storage.getPendingOtpChallenge();

    if (accessToken == null && refreshToken == null) {
      if (pendingChallenge != null) {
        return SessionCheckResult(
          outcome: SessionCheckOutcome.pendingOtpVerification,
          pendingChallenge: pendingChallenge,
        );
      }
      return const SessionCheckResult(
        outcome: SessionCheckOutcome.unauthenticated,
      );
    }

    if (accessToken != null) {
      try {
        final user = await _remote.fetchCurrentUser(accessToken);
        if (!user.emailVerified) {
          await _storage.clearSessionTokens();
          return const SessionCheckResult(
            outcome: SessionCheckOutcome.unauthenticated,
          );
        }
        return SessionCheckResult(
          outcome: SessionCheckOutcome.authenticated,
          user: user,
        );
      } on AuthException catch (e) {
        if (e.code == 'NETWORK_ERROR') rethrow;
      }
    }

    if (refreshToken != null) {
      try {
        final rememberMe = await _storage.getRememberMe();
        final refreshed = await _remote.refresh(refreshToken: refreshToken);
        await _storage.saveTokens(
          accessToken: refreshed.accessToken,
          refreshToken: refreshed.refreshToken,
          rememberMe: rememberMe,
          email: refreshed.user.email,
        );
        return SessionCheckResult(
          outcome: SessionCheckOutcome.authenticated,
          user: refreshed.user,
        );
      } on AuthException catch (e) {
        if (e.code == 'NETWORK_ERROR') rethrow;
        await _storage.clearSessionTokens();
        return SessionCheckResult(
          outcome: SessionCheckOutcome.sessionExpired,
          message: e.message,
        );
      }
    }

    await _storage.clearSessionTokens();
    return const SessionCheckResult(
      outcome: SessionCheckOutcome.sessionExpired,
    );
  }

  @override
  Future<OtpChallengeMeta> requestRegistrationOtp({
    required String fullName,
    required String email,
  }) async {
    final challenge = await _remote.requestRegistrationOtp(
      fullName: fullName,
      email: email,
    );
    await _storage.savePendingOtpChallenge(challenge);
    return challenge;
  }

  @override
  Future<OtpChallengeMeta> resendOtp({
    required String email,
    required OtpPurpose purpose,
  }) async {
    final challenge = await _remote.resendOtp(email: email, purpose: purpose);
    if (purpose == OtpPurpose.registration) {
      await _storage.savePendingOtpChallenge(challenge);
    }
    return challenge;
  }

  @override
  Future<VerifiedRegistrationSession> verifyRegistrationOtp({
    required String email,
    required String otp,
  }) async {
    final verified = await _remote.verifyRegistrationOtp(
      email: email,
      otp: otp,
    );
    await _storage.clearPendingOtpChallenge();
    return verified;
  }

  @override
  Future<void> cancelPendingRegistration({required String email}) async {
    try {
      await _remote.cancelPendingRegistration(email: email);
    } catch (_) {
      // Always clear local state even if momentarily offline
    } finally {
      await _storage.clearPendingOtpChallenge();
    }
  }

  @override
  Future<({AuthUser user, String message})> completeRegistration({
    required String registrationToken,
    required String email,
    required String password,
    required bool acceptedTerms,
    required bool acceptedPrivacy,
  }) async {
    final result = await _remote.completeRegistration(
      registrationToken: registrationToken,
      email: email,
      password: password,
      acceptedTerms: acceptedTerms,
      acceptedPrivacy: acceptedPrivacy,
    );
    await _storage.clearPendingOtpChallenge();
    return result;
  }

  @override
  Future<AuthUser> login({
    required String email,
    required String password,
    required bool rememberMe,
  }) async {
    final result = await _remote.login(
      email: email,
      password: password,
      rememberMe: rememberMe,
    );
    await _storage.saveTokens(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
      rememberMe: rememberMe,
      email: result.user.email,
    );
    await _storage.clearPendingOtpChallenge();
    return result.user;
  }

  @override
  Future<void> logout() async {
    final accessToken = await _storage.getAccessToken();
    try {
      if (accessToken != null) {
        await _remote.logout(accessToken);
      }
    } catch (_) {
      // Clear local session securely even if network is unavailable
    } finally {
      await _storage.clearSessionTokens();
    }
  }

  @override
  Future<OtpChallengeMeta> requestPasswordReset({required String email}) {
    return _remote.requestPasswordReset(email: email);
  }

  @override
  Future<String> verifyPasswordResetOtp({
    required String email,
    required String otp,
  }) {
    return _remote.verifyPasswordResetOtp(email: email, otp: otp);
  }

  @override
  Future<String> confirmPasswordReset({
    required String resetToken,
    required String newPassword,
  }) async {
    final msg = await _remote.confirmPasswordReset(
      resetToken: resetToken,
      newPassword: newPassword,
    );
    await _storage.clearSessionTokens();
    return msg;
  }

  @override
  Future<String?> getRememberedEmail() => _storage.getRememberedEmail();
}
