/// Build-time settings: `flutter run --dart-define=API_URL=https://api.hoccung.com`.
abstract final class AppConfig {
  /// hoccung-backend, without `/v1`. Default: the backend on this computer (`uvicorn --port 8000`).
  /// The Android emulator reaches this computer at 10.0.2.2.
  static const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:8000');
}
