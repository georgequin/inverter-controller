part of 'history_cubit.dart';

class HistoryState extends Equatable {
  const HistoryState({
    this.range = HistoryRange.today,
    this.readings = const [],
    this.loading = false,
    this.error,
  });

  final HistoryRange range;
  final List<InverterReading> readings;
  final bool loading;
  final String? error;

  HistoryState copyWith({
    HistoryRange? range,
    List<InverterReading>? readings,
    bool? loading,
    String? error,
    bool clearError = false,
  }) {
    return HistoryState(
      range: range ?? this.range,
      readings: readings ?? this.readings,
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
    );
  }

  @override
  List<Object?> get props => [range, readings, loading, error];
}
