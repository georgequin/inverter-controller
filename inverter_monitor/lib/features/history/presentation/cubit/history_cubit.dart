import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/models/inverter_reading.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_error.dart';

part 'history_state.dart';

enum HistoryRange { today, week, month }

extension HistoryRangeX on HistoryRange {
  String get label => switch (this) {
        HistoryRange.today => 'Today',
        HistoryRange.week => '7 days',
        HistoryRange.month => '30 days',
      };

  Duration get span => switch (this) {
        HistoryRange.today => const Duration(days: 1),
        HistoryRange.week => const Duration(days: 7),
        HistoryRange.month => const Duration(days: 30),
      };
}

class HistoryCubit extends Cubit<HistoryState> {
  HistoryCubit(this._api) : super(const HistoryState());

  final ApiClient _api;

  Future<void> load([HistoryRange? range]) async {
    final r = range ?? state.range;
    emit(state.copyWith(range: r, loading: true, clearError: true));
    try {
      final now = DateTime.now();
      final from = r == HistoryRange.today
          ? DateTime(now.year, now.month, now.day)
          : now.subtract(r.span);
      final rows = await _api.getHistory(from: from, to: now, limit: 2000);
      emit(state.copyWith(readings: rows, loading: false));
    } catch (e) {
      emit(state.copyWith(loading: false, error: friendlyError(e)));
    }
  }
}
