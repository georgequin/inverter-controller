import 'package:shared_preferences/shared_preferences.dart';
import 'app_config.dart';

/// Runtime configuration backed by SharedPreferences.
/// Holds the backend base URL and API key so the user can point the app at
/// their deployed server without rebuilding.
class ConfigService {
  ConfigService(this._prefs);

  final SharedPreferences _prefs;

  static const _kBaseUrl = 'base_url';
  static const _kApiKey = 'api_key';

  String get baseUrl => _prefs.getString(_kBaseUrl) ?? AppConfig.defaultBaseUrl;
  String get apiKey => _prefs.getString(_kApiKey) ?? AppConfig.defaultApiKey;
  String get wsUrl => AppConfig.wsUrlFromBase(baseUrl);

  Future<void> setBaseUrl(String value) => _prefs.setString(_kBaseUrl, value.trim());
  Future<void> setApiKey(String value) => _prefs.setString(_kApiKey, value.trim());
}
