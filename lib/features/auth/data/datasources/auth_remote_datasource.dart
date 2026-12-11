import 'package:dio/dio.dart';
import 'package:kharchaabook/core/config/api_config.dart';
import 'package:kharchaabook/features/auth/domain/entities/auth_challenge.dart';
import 'package:kharchaabook/features/auth/domain/entities/auth_user.dart';

class AuthRemoteDataSource {
  AuthRemoteDataSource([Dio? dio])
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: ApiConfig.authBaseUrl,
              connectTimeout: const Duration(seconds: 45),
              receiveTimeout: const Duration(seconds: 60),
              headers: const {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
            ),
          );

  final Dio _dio;

  Future<OtpChallengeMeta> requestRegistrationOtp({
    required String fullName,
    required String email,
  }) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/register/request-otp',
        data: {'fullName': fullName, 'email': email},
      );
      final data = Map<String, dynamic>.from(res.data!);
      data['fullName'] = fullName.trim();
      return OtpChallengeMeta.fromJson(data);
    });
  }

  Future<OtpChallengeMeta> resendOtp({
    required String email,
    required OtpPurpose purpose,
  }) async {
    return _guard(() async {
      final path = purpose == OtpPurpose.registration
          ? '/register/resend-otp'
          : '/resend-otp';
      final res = await _dio.post<Map<String, dynamic>>(
        path,
        data: {'email': email, 'purpose': purpose.apiValue},
      );
      return OtpChallengeMeta.fromJson(res.data!);
    });
  }

  Future<VerifiedRegistrationSession> verifyRegistrationOtp({
    required String email,
    required String otp,
  }) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/register/verify-otp',
        data: {'email': email, 'otp': otp},
      );
      final data = res.data!;
      final ttl = (data['expiresInSeconds'] as num?)?.toInt() ?? 600;
      return VerifiedRegistrationSession(
        registrationToken: data['registrationToken'] as String,
        verifiedEmail: data['verifiedEmail'] as String,
        fullName: data['fullName'] as String,
        expiresAt: DateTime.now().add(Duration(seconds: ttl)),
      );
    });
  }

  Future<void> cancelPendingRegistration({required String email}) async {
    await _guard(() async {
      await _dio.post<Map<String, dynamic>>(
        '/register/cancel',
        data: {'email': email},
      );
    });
  }

  Future<({AuthUser user, String message})> completeRegistration({
    required String registrationToken,
    required String email,
    required String password,
    required bool acceptedTerms,
    required bool acceptedPrivacy,
  }) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/register/complete',
        data: {
          'registrationToken': registrationToken,
          'email': email,
          'password': password,
          'acceptedTerms': acceptedTerms,
          'acceptedPrivacy': acceptedPrivacy,
        },
      );
      final data = res.data!;
      return (
        user: AuthUser.fromJson(data['user'] as Map<String, dynamic>),
        message:
            (data['message'] as String?) ??
            'Account created successfully! Please sign in.',
      );
    });
  }

  Future<({String accessToken, String refreshToken, AuthUser user})> login({
    required String email,
    required String password,
    required bool rememberMe,
  }) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/login',
        data: {'email': email, 'password': password, 'rememberMe': rememberMe},
      );
      final data = res.data!;
      return (
        accessToken: data['accessToken'] as String,
        refreshToken: data['refreshToken'] as String,
        user: AuthUser.fromJson(data['user'] as Map<String, dynamic>),
      );
    });
  }

  Future<({String accessToken, String refreshToken, AuthUser user})> refresh({
    required String refreshToken,
  }) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/refresh',
        data: {'refreshToken': refreshToken},
      );
      final data = res.data!;
      return (
        accessToken: data['accessToken'] as String,
        refreshToken: data['refreshToken'] as String,
        user: AuthUser.fromJson(data['user'] as Map<String, dynamic>),
      );
    });
  }

  Future<AuthUser> fetchCurrentUser(String accessToken) async {
    return _guard(() async {
      final res = await _dio.get<Map<String, dynamic>>(
        '/me',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
      return AuthUser.fromJson(res.data!['user'] as Map<String, dynamic>);
    });
  }

  Future<void> logout(String accessToken) async {
    await _guard(() async {
      await _dio.post<Map<String, dynamic>>(
        '/logout',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
    });
  }

  Future<String> deleteAccount({
    required String accessToken,
    required String password,
  }) async {
    return _guard(() async {
      final res = await _dio.delete<Map<String, dynamic>>(
        '/account',
        data: {'password': password},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
      return (res.data?['message'] as String?) ??
          'Your KharchaaBook account has been permanently deleted.';
    });
  }

  Future<OtpChallengeMeta> requestPasswordReset({required String email}) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/forgot-password',
        data: {'email': email},
      );
      return OtpChallengeMeta.fromJson(res.data!);
    });
  }

  Future<String> verifyPasswordResetOtp({
    required String email,
    required String otp,
  }) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/password-reset/verify',
        data: {'email': email, 'otp': otp},
      );
      return res.data!['resetToken'] as String;
    });
  }

  Future<String> confirmPasswordReset({
    required String resetToken,
    required String newPassword,
  }) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/password-reset/confirm',
        data: {'resetToken': resetToken, 'newPassword': newPassword},
      );
      return (res.data?['message'] as String?) ??
          'Password updated successfully. Please sign in.';
    });
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (e) {
      throw _mapDioError(e);
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(
        code: 'UNEXPECTED_ERROR',
        message: 'Something unexpected happened. Please try again.',
      );
    }
  }

  AuthException _mapDioError(DioException e) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.connectionError) {
      return const AuthException(
        code: 'NETWORK_ERROR',
        message:
            'Unable to reach KharchaaBook servers. Check your internet connection and try again.',
      );
    }

    final data = e.response?.data;
    if (data is Map<String, dynamic>) {
      final code = (data['code'] as String?) ?? 'SERVER_ERROR';
      final message =
          (data['message'] as String?) ??
          'Request could not be completed. Please try again.';
      return AuthException(code: code, message: message, details: data);
    }

    final statusCode = e.response?.statusCode ?? 0;
    if (statusCode == 401) {
      return const AuthException(
        code: 'SESSION_EXPIRED',
        message: 'Your session has expired. Please sign in again.',
      );
    }
    if (statusCode == 429) {
      return const AuthException(
        code: 'RATE_LIMITED',
        message: 'Too many requests. Please wait a moment and try again.',
      );
    }
    if (statusCode >= 500) {
      return const AuthException(
        code: 'SERVER_ERROR',
        message: 'Our server encountered an error. Please try again shortly.',
      );
    }

    return const AuthException(
      code: 'NETWORK_ERROR',
      message: 'Network error occurred. Please check your connection.',
    );
  }
}
