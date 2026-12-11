import 'package:flutter/foundation.dart';

/// Centralized API endpoint configuration for the KharchaaBook Auth Backend.
///
/// Defaults to `http://127.0.0.1:4000/api/v1/auth` (works directly on a
/// USB-connected Android phone via `adb reverse tcp:4000 tcp:4000`).
/// Override for Wi-Fi LAN or production HTTPS using:
/// `flutter run --dart-define=API_BASE_URL=https://your-domain/api/v1/auth`
abstract final class ApiConfig {
  static const String _envBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static String get authBaseUrl {
    if (_envBaseUrl.isNotEmpty) {
      return _envBaseUrl.endsWith('/')
          ? _envBaseUrl.substring(0, _envBaseUrl.length - 1)
          : _envBaseUrl;
    }
    if (kIsWeb) {
      return 'http://localhost:4000/api/v1/auth';
    }
    return 'http://127.0.0.1:4000/api/v1/auth';
  }
}
