import 'package:dio/dio.dart';
import '../config/config_service.dart';
import '../models/inverter_reading.dart';

/// REST client for the inverter backend. Reads base URL + API key from
/// ConfigService on every call so Settings changes take effect immediately.
class ApiClient {
  ApiClient(this._config);

  final ConfigService _config;

  Dio _dio() => Dio(BaseOptions(
        baseUrl: _config.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        headers: {'x-api-key': _config.apiKey},
      ));

  Future<InverterReading?> getLatest() async {
    final res = await _dio().get('/api/inverter/latest');
    if (res.data == null || res.data is! Map) return null;
    return InverterReading.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<List<InverterReading>> getHistory({
    DateTime? from,
    DateTime? to,
    int limit = 1000,
  }) async {
    final res = await _dio().get('/api/inverter/history', queryParameters: {
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
      'limit': limit,
    });
    final list = (res.data as List?) ?? const [];
    return list
        .map((e) => InverterReading.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<Map<String, dynamic>> getStatsToday() async {
    final res = await _dio().get('/api/inverter/stats/today');
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<List<Map<String, dynamic>>> getCommandCatalog() async {
    final res = await _dio().get('/api/inverter/commands/catalog');
    final list = (res.data as List?) ?? const [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> listCommands({int limit = 50}) async {
    final res =
        await _dio().get('/api/inverter/commands', queryParameters: {'limit': limit});
    final list = (res.data as List?) ?? const [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// Send a friendly command: { type, params } OR a raw PI30 string.
  Future<Map<String, dynamic>> sendCommand({
    String? type,
    Map<String, dynamic>? params,
    String? rawCommand,
  }) async {
    final body = <String, dynamic>{};
    if (rawCommand != null) {
      body['rawCommand'] = rawCommand;
    } else {
      body['type'] = type;
      if (params != null) body['params'] = params;
    }
    final res = await _dio().post('/api/inverter/commands', data: body);
    return Map<String, dynamic>.from(res.data as Map);
  }
}
