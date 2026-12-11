import 'package:dio/dio.dart';
import 'package:kharchaabook/core/config/api_config.dart';
import 'package:kharchaabook/features/auth/data/datasources/secure_session_storage.dart';
import 'package:kharchaabook/features/splits/domain/split_models.dart';

class SplitApiException implements Exception {
  const SplitApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

class SplitRemoteDataSource {
  SplitRemoteDataSource({
    required SecureSessionStorage storage,
    Dio? dio,
  }) : _storage = storage,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: _deriveSplitsBaseUrl(),
               connectTimeout: const Duration(seconds: 12),
               receiveTimeout: const Duration(seconds: 18),
               headers: const {
                 'Content-Type': 'application/json',
                 'Accept': 'application/json',
               },
             ),
           );

  final SecureSessionStorage _storage;
  final Dio _dio;

  static String _deriveSplitsBaseUrl() {
    final authUrl = ApiConfig.authBaseUrl;
    if (authUrl.endsWith('/auth')) {
      return '${authUrl.substring(0, authUrl.length - 5)}/splits';
    }
    return '$authUrl/splits';
  }

  Future<Options> _authHeaders() async {
    final token = await _storage.getAccessToken();
    return Options(
      headers: {if (token != null) 'Authorization': 'Bearer $token'},
    );
  }

  Future<T> _withTokenRefresh<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        final refreshed = await _tryRefreshSession();
        if (refreshed) {
          try {
            return await request();
          } on DioException catch (retryErr) {
            throw _toException(retryErr);
          }
        }
      }
      throw _toException(e);
    }
  }

  SplitApiException _toException(DioException e) {
    final data = e.response?.data;
    if (data is Map<String, dynamic> && data['message'] is String) {
      return SplitApiException(data['message'] as String);
    }
    return const SplitApiException(
      'Unable to update split bills right now. Please try again.',
    );
  }

  Future<bool> _tryRefreshSession() async {
    final refreshToken = await _storage.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return false;
    try {
      final authDio = Dio(
        BaseOptions(
          baseUrl: ApiConfig.authBaseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 12),
        ),
      );
      final res = await authDio.post<Map<String, dynamic>>(
        '/refresh',
        data: {'refreshToken': refreshToken},
      );
      final data = res.data;
      if (data == null) return false;
      final newAccess = data['accessToken'] as String?;
      final newRefresh = data['refreshToken'] as String?;
      final userMap = data['user'] as Map<String, dynamic>?;
      if (newAccess == null || newRefresh == null) return false;

      final rememberMe = await _storage.getRememberMe();
      final email =
          (userMap?['email'] as String?) ??
          (await _storage.getRememberedEmail()) ??
          '';
      await _storage.saveTokens(
        accessToken: newAccess,
        refreshToken: newRefresh,
        rememberMe: rememberMe,
        email: email,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<SplitSummary> fetchSplits() {
    return _withTokenRefresh(() async {
      final res = await _dio.get<Map<String, dynamic>>(
        '/',
        options: await _authHeaders(),
      );
      return SplitSummary.fromJson(res.data!);
    });
  }

  Future<SplitBill> createSplitBill({
    String? transactionId,
    required String title,
    required double totalAmount,
    required String category,
    required List<SplitParticipantDraft> participants,
  }) {
    return _withTokenRefresh(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/',
        data: {
          'transactionId': ?transactionId,
          'title': title.trim(),
          'totalAmount': totalAmount,
          'category': category.trim(),
          'participants': participants.map((e) => e.toJson()).toList(),
        },
        options: await _authHeaders(),
      );
      return SplitBill.fromJson(res.data!['bill'] as Map<String, dynamic>);
    });
  }

  Future<void> confirmSettlement(String participantId) {
    return _withTokenRefresh(() async {
      await _dio.post<Map<String, dynamic>>(
        '/participants/$participantId/confirm',
        options: await _authHeaders(),
      );
    });
  }

  Future<void> dismissMatch(String participantId) {
    return _withTokenRefresh(() async {
      await _dio.post<Map<String, dynamic>>(
        '/participants/$participantId/dismiss-match',
        options: await _authHeaders(),
      );
    });
  }

  Future<void> settleCash(String participantId) {
    return _withTokenRefresh(() async {
      await _dio.post<Map<String, dynamic>>(
        '/participants/$participantId/settle-cash',
        options: await _authHeaders(),
      );
    });
  }

  Future<List<SplitCreditCandidate>> fetchCandidateCredits(
    String participantId,
  ) {
    return _withTokenRefresh(() async {
      final res = await _dio.get<Map<String, dynamic>>(
        '/participants/$participantId/candidate-credits',
        options: await _authHeaders(),
      );
      final list = (res.data?['candidates'] as List<dynamic>?) ?? const [];
      return list
          .map((e) => SplitCreditCandidate.fromJson(e as Map<String, dynamic>))
          .toList();
    });
  }

  Future<void> settleOnline(
    String participantId, {
    String? transactionId,
    String? senderNote,
  }) {
    return _withTokenRefresh(() async {
      await _dio.post<Map<String, dynamic>>(
        '/participants/$participantId/settle-online',
        data: {'transactionId': ?transactionId, 'senderNote': ?senderNote},
        options: await _authHeaders(),
      );
    });
  }

  Future<void> deleteSplitBill(String billId) {
    return _withTokenRefresh(() async {
      await _dio.delete<Map<String, dynamic>>(
        '/$billId',
        options: await _authHeaders(),
      );
    });
  }
}
