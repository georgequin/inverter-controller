import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/models/inverter_reading.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/ws_client.dart';

part 'dashboard_state.dart';

class DashboardCubit extends Cubit<DashboardState> {
  DashboardCubit(this._api, this._ws) : super(const DashboardState());

  final ApiClient _api;
  final WsClient _ws;

  StreamSubscription<InverterReading>? _readingSub;
  StreamSubscription<WsStatus>? _statusSub;

  Future<void> start() async {
    // Live stream first.
    _statusSub = _ws.status.listen((s) => emit(state.copyWith(status: s)));
    _readingSub = _ws.readings.listen((r) {
      emit(state.copyWith(reading: r, lastUpdated: DateTime.now(), clearError: true));
    });
    _ws.connect();

    // Seed with the latest REST value so the UI isn't blank before the first
    // WebSocket frame arrives.
    try {
      final latest = await _api.getLatest();
      if (latest != null && state.reading == null) {
        emit(state.copyWith(reading: latest, lastUpdated: DateTime.now()));
      }
    } catch (e) {
      emit(state.copyWith(error: friendlyError(e)));
    }
  }

  Future<void> refresh() async {
    try {
      final latest = await _api.getLatest();
      emit(state.copyWith(reading: latest, lastUpdated: DateTime.now(), clearError: true));
    } catch (e) {
      emit(state.copyWith(error: friendlyError(e)));
    }
  }

  @override
  Future<void> close() {
    _readingSub?.cancel();
    _statusSub?.cancel();
    return super.close();
  }
}
