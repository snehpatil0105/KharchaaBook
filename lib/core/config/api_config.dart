/// Centralized API endpoint configuration for the KharchaaBook Backend.
///
/// Defaults to the live 24/7 cloud server (`https://kharchaabook-api.onrender.com/api/v1/auth`)
/// so any Android phone works anywhere over mobile data / Wi-Fi even when the laptop is off.
/// Override for local USB development if needed using:
/// `flutter run --dart-define=API_BASE_URL=http://127.0.0.1:4000/api/v1/auth`
abstract final class ApiConfig {
  static const String _liveCloudAuthUrl =
      'https://kharchaabook-api.onrender.com/api/v1/auth';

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
    return _liveCloudAuthUrl;
  }
}
