import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/status.dart' as ws_status;
import '../config/config_service.dart';
import '../models/inverter_reading.dart';

enum WsStatus { connecting, live, offline }

/// WebSocket client for the backend /ws feed with auto-reconnect.
/// Emits parsed InverterReading objects and a connection-status stream.
class WsClient {
  WsClient(this._config);

  final ConfigService _config;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _reconnectTimer;
  bool _closedByUser = false;

  final _readings = StreamController<InverterReading>.broadcast();
  final _status = StreamController<WsStatus>.broadcast();

  Stream<InverterReading> get readings => _readings.stream;
  Stream<WsStatus> get status => _status.stream;

  void connect() {
    _closedByUser = false;
    _openSocket();
  }

  void _openSocket() {
    _status.add(WsStatus.connecting);
    try {
      final channel = WebSocketChannel.connect(Uri.parse(_config.wsUrl));
      _channel = channel;
      _sub = channel.stream.listen(
        _onMessage,
        onDone: _onDone,
        onError: (_) => _onDone(),
        cancelOnError: true,
      );
      _status.add(WsStatus.live);
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _onMessage(dynamic raw) {
    try {
      final msg = jsonDecode(raw as String) as Map<String, dynamic>;
      final type = msg['type'];
      final data = msg['data'];
      if (type == 'reading' && data is Map) {
        _readings.add(InverterReading.fromJson(Map<String, dynamic>.from(data)));
      } else if (type == 'hello' && data is Map && data['latest'] is Map) {
        _readings.add(
          InverterReading.fromJson(Map<String, dynamic>.from(data['latest'] as Map)),
        );
      }
      // 'command' events are ignored here; the Settings screen polls REST.
    } catch (_) {
      // ignore malformed frames
    }
  }

  void _onDone() {
    _status.add(WsStatus.offline);
    if (!_closedByUser) _scheduleReconnect();
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      if (!_closedByUser) _openSocket();
    });
  }

  /// Reconnect immediately, e.g. after the user changes the server URL.
  void reconnect() {
    _teardown();
    _openSocket();
  }

  void _teardown() {
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close(ws_status.normalClosure);
    } catch (_) {}
    _channel = null;
  }

  void dispose() {
    _closedByUser = true;
    _reconnectTimer?.cancel();
    _teardown();
    _readings.close();
    _status.close();
  }
}
