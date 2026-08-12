/// Compile-time defaults. All of these can be overridden at runtime in the
/// Settings screen (persisted via SharedPreferences).
class AppConfig {
  AppConfig._();

  /// Default backend base URL. Override in Settings (persisted via
  /// SharedPreferences) if pointing at a local dev server instead -
  /// e.g. http://10.0.2.2:3000 for the Android emulator.
  static const String defaultBaseUrl = 'https://inverter.echobitsone.com';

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
