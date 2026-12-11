import 'package:dio/dio.dart';
import 'package:kharchaabook/core/config/api_config.dart';
import 'package:kharchaabook/features/auth/data/datasources/secure_session_storage.dart';
import 'package:kharchaabook/features/dashboard/domain/finance_models.dart';

/// Authenticated REST client for `/api/v1/finance/*` with automatic 401
/// access-token refresh using the existing `/api/v1/auth/refresh` endpoint.
class FinanceRemoteDataSource {
  FinanceRemoteDataSource({
    required SecureSessionStorage storage,
    Dio? dio,
  })  : _storage = storage,
        _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: _deriveFinanceBaseUrl(),
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 15),
                headers: const {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
              ),
            );

  final SecureSessionStorage _storage;
  final Dio _dio;

  static String _deriveFinanceBaseUrl() {
    final authUrl = ApiConfig.authBaseUrl;
    if (authUrl.endsWith('/auth')) {
      return '${authUrl.substring(0, authUrl.length - 5)}/finance';
    }
    return '$authUrl/finance';
  }

  Future<Options> _authHeaders() async {
    final token = await _storage.getAccessToken();
    return Options(
      headers: {
        if (token != null) 'Authorization': 'Bearer $token',
      },
    );
  }

  /// Automatically refreshes the short-lived 15-minute access token if a finance
  /// call receives HTTP 401, then retries the original request seamlessly.
  Future<T> _withTokenRefresh<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        final refreshed = await _tryRefreshSession();
        if (refreshed) {
          return await request();
        }
      }
      rethrow;
    }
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
      final email = (userMap?['email'] as String?) ??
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

  Future<DashboardSummary> fetchDashboard({required String month}) {
    return _withTokenRefresh(() async {
      final res = await _dio.get<Map<String, dynamic>>(
        '/dashboard',
        queryParameters: {'month': month},
        options: await _authHeaders(),
      );
      return DashboardSummary.fromJson(res.data!);
    });
  }

  Future<List<FinanceTransaction>> listTransactions({
    String? month,
    String? type,
    String? category,
    String? search,
  }) {
    return _withTokenRefresh(() async {
      final res = await _dio.get<Map<String, dynamic>>(
        '/transactions',
        queryParameters: {
          'month': ?month,
          'type': ?type,
          'category': ?category,
          if (search != null && search.trim().isNotEmpty)
            'search': search.trim(),
        },
        options: await _authHeaders(),
      );
      final list = (res.data?['transactions'] as List<dynamic>?) ?? const [];
      return list
          .map((e) => FinanceTransaction.fromJson(e as Map<String, dynamic>))
          .toList();
    });
  }

  Future<({bool created, String? id})> createTransaction(
    FinanceTransaction tx,
  ) {
    return _withTokenRefresh(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/transactions',
        data: tx.toCreateJson(),
        options: await _authHeaders(),
      );
      final created = (res.data?['created'] as bool?) ?? true;
      final txMap = res.data?['transaction'] as Map<String, dynamic>?;
      return (created: created, id: txMap?['id'] as String?);
    });
  }

  Future<({int inserted, int skipped})> syncBatch(
    List<FinanceTransaction> items,
  ) {
    if (items.isEmpty) return Future.value((inserted: 0, skipped: 0));
    return _withTokenRefresh(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/transactions/sync-batch',
        data: {
          'transactions': items.map((e) => e.toCreateJson()).toList(),
        },
        options: await _authHeaders(),
      );
      return (
        inserted: (res.data?['insertedCount'] as num?)?.toInt() ?? 0,
        skipped: (res.data?['skippedDuplicatesCount'] as num?)?.toInt() ?? 0,
      );
    });
  }

  Future<void> updateTransaction(FinanceTransaction tx) {
    return _withTokenRefresh(() async {
      await _dio.put<Map<String, dynamic>>(
        '/transactions/${tx.id}',
        data: tx.toCreateJson(),
        options: await _authHeaders(),
      );
    });
  }

  Future<void> deleteTransaction(String id) {
    return _withTokenRefresh(() async {
      await _dio.delete<Map<String, dynamic>>(
        '/transactions/$id',
        options: await _authHeaders(),
      );
    });
  }

  Future<double> updateBudget(double monthlyBudget) {
    return _withTokenRefresh(() async {
      final res = await _dio.put<Map<String, dynamic>>(
        '/budget',
        data: {'monthlyBudget': monthlyBudget},
        options: await _authHeaders(),
      );
      return (res.data?['monthlyBudget'] as num).toDouble();
    });
  }
}
