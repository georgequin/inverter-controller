/// Compile-time defaults. All of these can be overridden at runtime in the
/// Settings screen (persisted via SharedPreferences).
class AppConfig {
  AppConfig._();

  /// Default backend base URL.
  /// - Android emulator reaches the host machine at 10.0.2.2
  /// - On a real device, use your VPS URL, e.g. https://inverter.example.com
  static const String defaultBaseUrl = 'http://10.0.2.2:3000';

  /// Must match the backend's API_KEY (sent as x-api-key).
  static const String defaultApiKey = '';

  /// Derive the WebSocket URL (/ws) from an HTTP(S) base URL.
  static String wsUrlFromBase(String baseUrl) {
    final u = Uri.parse(baseUrl);
    final scheme = u.scheme == 'https' ? 'wss' : 'ws';
    final authority = u.hasPort ? '${u.host}:${u.port}' : u.host;
    return '$scheme://$authority/ws';
  }
}
