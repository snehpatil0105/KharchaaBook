import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:kharchaabook/features/auth/domain/entities/auth_challenge.dart';

/// Encrypted local storage for authentication tokens and persistent OTP timer
/// metadata (so countdowns survive app minimize, navigation, and restart).
class SecureSessionStorage {
  SecureSessionStorage([FlutterSecureStorage? storage])
    : _storage =
          storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  final FlutterSecureStorage _storage;

  static const _keyAccessToken = 'kb_auth_access_token';
  static const _keyRefreshToken = 'kb_auth_refresh_token';
  static const _keyRememberMe = 'kb_auth_remember_me';
  static const _keyRememberedEmail = 'kb_auth_remembered_email';
  static const _keyPendingOtpChallenge = 'kb_auth_pending_otp_challenge';

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    required bool rememberMe,
    required String email,
  }) async {
    await _storage.write(key: _keyAccessToken, value: accessToken);
    await _storage.write(key: _keyRefreshToken, value: refreshToken);
    await _storage.write(key: _keyRememberMe, value: rememberMe ? '1' : '0');
    if (rememberMe) {
      await _storage.write(key: _keyRememberedEmail, value: email);
    } else {
      await _storage.delete(key: _keyRememberedEmail);
    }
  }

  Future<String?> getAccessToken() => _storage.read(key: _keyAccessToken);
  Future<String?> getRefreshToken() => _storage.read(key: _keyRefreshToken);

  Future<bool> getRememberMe() async {
    return (await _storage.read(key: _keyRememberMe)) == '1';
  }

  Future<String?> getRememberedEmail() =>
      _storage.read(key: _keyRememberedEmail);

  Future<void> savePendingOtpChallenge(OtpChallengeMeta challenge) async {
    await _storage.write(
      key: _keyPendingOtpChallenge,
      value: jsonEncode(challenge.toJson()),
    );
  }

  Future<OtpChallengeMeta?> getPendingOtpChallenge() async {
    final raw = await _storage.read(key: _keyPendingOtpChallenge);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final meta = OtpChallengeMeta.fromJson(map);
      // Discard stale challenges only if both OTP expiry & cooldown passed long ago
      if (meta.remainingExpirySeconds() == 0 &&
          meta.remainingCooldownSeconds() == 0 &&
          DateTime.now().difference(meta.expiresAt).inMinutes > 10) {
        await clearPendingOtpChallenge();
        return null;
      }
      return meta;
    } catch (_) {
      await clearPendingOtpChallenge();
      return null;
    }
  }

  Future<void> clearPendingOtpChallenge() =>
      _storage.delete(key: _keyPendingOtpChallenge);

  Future<void> clearSessionTokens() async {
    await _storage.delete(key: _keyAccessToken);
    await _storage.delete(key: _keyRefreshToken);
    await _storage.delete(key: _keyRememberMe);
  }
}
