part of 'dashboard_cubit.dart';

class DashboardState extends Equatable {
  const DashboardState({
    this.reading,
    this.status = WsStatus.connecting,
    this.lastUpdated,
    this.error,
  });

  final InverterReading? reading;
  final WsStatus status;
  final DateTime? lastUpdated;
  final String? error;

  DashboardState copyWith({
    InverterReading? reading,
    WsStatus? status,
    DateTime? lastUpdated,
    String? error,
    bool clearError = false,
  }) {
    return DashboardState(
      reading: reading ?? this.reading,
      status: status ?? this.status,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      error: clearError ? null : (error ?? this.error),
    );
  }

  @override
  List<Object?> get props => [reading, status, lastUpdated, error];
}
