import 'package:dio/dio.dart';
import 'package:kharchaabook/core/config/api_config.dart';
import 'package:kharchaabook/features/auth/data/datasources/secure_session_storage.dart';
import 'package:kharchaabook/features/parental/domain/parental_models.dart';

class ParentalApiException implements Exception {
  const ParentalApiException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

class ParentalRemoteDataSource {
  ParentalRemoteDataSource({
    required SecureSessionStorage storage,
    Dio? dio,
  }) : _storage = storage,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: _deriveParentalBaseUrl(),
               connectTimeout: const Duration(seconds: 12),
               receiveTimeout: const Duration(seconds: 20),
               headers: const {
                 'Content-Type': 'application/json',
                 'Accept': 'application/json',
               },
             ),
           );

  final SecureSessionStorage _storage;
  final Dio _dio;

  static String _deriveParentalBaseUrl() {
    final authUrl = ApiConfig.authBaseUrl;
    if (authUrl.endsWith('/auth')) {
      return '${authUrl.substring(0, authUrl.length - 5)}/parental';
    }
    return '$authUrl/parental';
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

  ParentalApiException _toException(DioException e) {
    final data = e.response?.data;
    if (data is Map<String, dynamic> && data['message'] is String) {
      return ParentalApiException(
        data['message'] as String,
        code: data['code'] as String?,
      );
    }
    if (e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.connectionTimeout) {
      return const ParentalApiException(
        'Unable to reach KharchaaBook server. Make sure USB/network connection is active.',
      );
    }
    return const ParentalApiException(
      'Something went wrong while updating parental settings. Please try again.',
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

  Future<ParentalOverview> fetchOverview({String? month}) {
    return _withTokenRefresh(() async {
      final res = await _dio.get<Map<String, dynamic>>(
        '/overview',
        queryParameters: {'month': ?month},
        options: await _authHeaders(),
      );
      return ParentalOverview.fromJson(res.data!);
    });
  }

  Future<ParentalProfile> updateSettings({
    bool? enabled,
    String? role,
    String? familyName,
    bool? inAppAlertsEnabled,
    bool? emailAlertsEnabled,
  }) {
    return _withTokenRefresh(() async {
      final res = await _dio.put<Map<String, dynamic>>(
        '/settings',
        data: {
          'enabled': ?enabled,
          'role': ?role,
          'familyName': ?familyName,
          'inAppAlertsEnabled': ?inAppAlertsEnabled,
          'emailAlertsEnabled': ?emailAlertsEnabled,
        },
        options: await _authHeaders(),
      );
      return ParentalProfile.fromJson(
        res.data!['profile'] as Map<String, dynamic>,
      );
    });
  }

  Future<
    ({
      String inviteId,
      String childName,
      String childEmailMasked,
      String relationship,
      int expiresInSeconds,
      int resendCooldownSeconds,
    })
  >
  requestChildLinkOtp({
    required String childEmail,
    required String relationship,
  }) {
    return _withTokenRefresh(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/children/request-otp',
        data: {
          'childEmail': childEmail.trim(),
          'relationship': relationship.trim(),
        },
        options: await _authHeaders(),
      );
      final d = res.data!;
      return (
        inviteId: d['inviteId'] as String,
        childName: d['childName'] as String,
        childEmailMasked: d['childEmailMasked'] as String,
        relationship: d['relationship'] as String,
        expiresInSeconds: (d['expiresInSeconds'] as num).toInt(),
        resendCooldownSeconds: (d['resendCooldownSeconds'] as num).toInt(),
      );
    });
  }

  Future<({String linkId, String childName})> verifyChildLinkOtp({
    required String inviteId,
    required String otp,
  }) {
    return _withTokenRefresh(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/children/verify-otp',
        data: {'inviteId': inviteId, 'otp': otp.trim()},
        options: await _authHeaders(),
      );
      final d = res.data!;
      return (
        linkId: d['linkId'] as String,
        childName: d['childName'] as String,
      );
    });
  }

  Future<void> cancelInvite(String inviteId) {
    return _withTokenRefresh(() async {
      await _dio.delete<Map<String, dynamic>>(
        '/invites/$inviteId',
        options: await _authHeaders(),
      );
    });
  }

  Future<ChildNode> updateChildBudgetAndSplits({
    required String linkId,
    required double monthlyBudget,
    String? relationship,
    bool? alertInApp,
    bool? alertEmail,
    required List<SubBudgetDraft> subBudgets,
  }) {
    return _withTokenRefresh(() async {
      final res = await _dio.put<Map<String, dynamic>>(
        '/children/$linkId/budget',
        data: {
          'monthlyBudget': monthlyBudget,
          'relationship': ?relationship,
          'alertInApp': ?alertInApp,
          'alertEmail': ?alertEmail,
          'subBudgets': subBudgets.map((e) => e.toJson()).toList(),
        },
        options: await _authHeaders(),
      );
      return ChildNode.fromJson(res.data!['child'] as Map<String, dynamic>);
    });
  }

  Future<ChildNode> addLockedExpenseForChild({
    required String linkId,
    required double amount,
    required String category,
    required String merchant,
    String? note,
  }) {
    return _withTokenRefresh(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/children/$linkId/expenses',
        data: {
          'amount': amount,
          'category': category.trim(),
          'merchant': merchant.trim(),
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        },
        options: await _authHeaders(),
      );
      return ChildNode.fromJson(res.data!['child'] as Map<String, dynamic>);
    });
  }

  Future<void> unlinkMember(String linkId) {
    return _withTokenRefresh(() async {
      await _dio.delete<Map<String, dynamic>>(
        '/children/$linkId',
        options: await _authHeaders(),
      );
    });
  }

  Future<TopUpRequest> createTopUpRequest({
    String? subBudgetId,
    required double requestedAmount,
    required String reason,
  }) {
    return _withTokenRefresh(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/topup-requests',
        data: {
          'subBudgetId': subBudgetId,
          'requestedAmount': requestedAmount,
          'reason': reason.trim(),
        },
        options: await _authHeaders(),
      );
      return TopUpRequest.fromJson(
        res.data!['request'] as Map<String, dynamic>,
      );
    });
  }

  Future<TopUpRequest> decideTopUpRequest({
    required String requestId,
    required String decision,
    String? responseNote,
  }) {
    return _withTokenRefresh(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/topup-requests/$requestId/decide',
        data: {
          'decision': decision,
          if (responseNote != null && responseNote.trim().isNotEmpty)
            'responseNote': responseNote.trim(),
        },
        options: await _authHeaders(),
      );
      return TopUpRequest.fromJson(
        res.data!['request'] as Map<String, dynamic>,
      );
    });
  }

  Future<List<ParentalAlert>> fetchAlerts() {
    return _withTokenRefresh(() async {
      final res = await _dio.get<Map<String, dynamic>>(
        '/alerts',
        options: await _authHeaders(),
      );
      final list = (res.data?['alerts'] as List<dynamic>?) ?? const [];
      return list
          .map((e) => ParentalAlert.fromJson(e as Map<String, dynamic>))
          .toList();
    });
  }

  Future<void> markAlertsRead({String? alertId}) {
    return _withTokenRefresh(() async {
      await _dio.post<Map<String, dynamic>>(
        '/alerts/mark-read',
        data: {'alertId': ?alertId},
        options: await _authHeaders(),
      );
    });
  }

  Future<void> deleteAlert(String alertId) {
    return _withTokenRefresh(() async {
      await _dio.delete<Map<String, dynamic>>(
        '/alerts/$alertId',
        options: await _authHeaders(),
      );
    });
  }

  Future<void> deleteAllAlerts() {
    return _withTokenRefresh(() async {
      await _dio.delete<Map<String, dynamic>>(
        '/alerts',
        options: await _authHeaders(),
      );
    });
  }
}
