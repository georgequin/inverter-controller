import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/config_service.dart';
import '../network/api_client.dart';
import '../network/ws_client.dart';

final getIt = GetIt.instance;

/// Manual dependency registration (no injectable/build_runner).
/// Call once in main() before runApp().
Future<void> configureDependencies() async {
  final prefs = await SharedPreferences.getInstance();

  getIt.registerSingleton<ConfigService>(ConfigService(prefs));
  getIt.registerLazySingleton<ApiClient>(() => ApiClient(getIt<ConfigService>()));
  // WsClient is a singleton so the whole app shares one live connection.
  getIt.registerLazySingleton<WsClient>(() => WsClient(getIt<ConfigService>()));
}
