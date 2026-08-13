import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/config/config_service.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/ws_client.dart';

part 'settings_state.dart';

class SettingsCubit extends Cubit<SettingsState> {
  SettingsCubit(this._config, this._api, this._ws)
      : super(SettingsState(baseUrl: _config.baseUrl, apiKey: _config.apiKey));

  final ConfigService _config;
  final ApiClient _api;
  final WsClient _ws;

  Future<void> loadCommandHistory() async {
    try {
      final cmds = await _api.listCommands(limit: 20);
      emit(state.copyWith(commands: cmds));
    } catch (_) {
      // non-fatal
    }
  }

  Future<void> saveConnection({required String baseUrl, required String apiKey}) async {
    await _config.setBaseUrl(baseUrl);
    await _config.setApiKey(apiKey);
    _ws.reconnect(); // pick up the new server immediately
    emit(state.copyWith(
      baseUrl: baseUrl,
      apiKey: apiKey,
      message: 'Connection settings saved',
    ));
  }

  Future<void> sendCommand({
    required String type,
    required Map<String, dynamic> params,
  }) async {
    emit(state.copyWith(sending: true, clearMessage: true));
    try {
      final res = await _api.sendCommand(type: type, params: params);
      emit(state.copyWith(
        sending: false,
        message: 'Queued: ${res['rawCommand'] ?? type} (#${res['id']})',
      ));
      await loadCommandHistory();
    } catch (e) {
      emit(state.copyWith(sending: false, message: friendlyError(e)));
    }
  }
}
