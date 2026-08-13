import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/models/inverter_reading.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/ws_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../cubit/dashboard_cubit.dart';
import '../widgets/metric_card.dart';
import '../widgets/system_status_panel.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => DashboardCubit(getIt<ApiClient>(), getIt<WsClient>())..start(),
      child: const _DashboardView(),
    );
  }
}

class _DashboardView extends StatelessWidget {
  const _DashboardView();

  String _fmt(num? v, {int digits = 1}) => v == null ? '--' : v.toStringAsFixed(digits);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inverter Monitor'),
        actions: [
          BlocBuilder<DashboardCubit, DashboardState>(
            buildWhen: (a, b) => a.status != b.status,
            builder: (context, state) => _ConnectionBadge(status: state.status),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: BlocBuilder<DashboardCubit, DashboardState>(
        builder: (context, state) {
          final r = state.reading;
          return RefreshIndicator(
            onRefresh: () => context.read<DashboardCubit>().refresh(),
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (state.error != null) _ErrorBanner(message: state.error!),
                _StatusLine(state: state),
                const SizedBox(height: 8),
                SystemStatusPanel(reading: r),
                const SizedBox(height: 10),
                if (r == null)
                  const _NoDataYet()
                else
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    childAspectRatio: 0.82,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    children: _cards(r),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _cards(InverterReading r) {
    final pvActive = (r.pvInputPower ?? 0) > 0;
    return [
      MetricCard(
        title: 'Battery',
        icon: Icons.battery_charging_full,
        accent: AppTheme.batteryColor(r.batteryCapacity),
        value: r.batteryCapacity?.toString() ?? '--',
        unit: '%',
        rows: [
          MapEntry('Voltage', '${_fmt(r.batteryVoltage, digits: 2)} V'),
          MapEntry('Charge', '${r.batteryChargingCurrent ?? '--'} A'),
          MapEntry('Discharge', '${r.batteryDischargeCurrent ?? '--'} A'),
        ],
      ),
      MetricCard(
        title: 'Solar',
        icon: Icons.wb_sunny,
        accent: pvActive ? AppTheme.yellow : AppTheme.grey,
        value: _fmt(r.pvInputPower, digits: 0),
        unit: 'W',
        rows: [
          MapEntry('PV Voltage', '${_fmt(r.pvInputVoltage)} V'),
          MapEntry('PV Current', '${_fmt(r.pvInputCurrent)} A'),
        ],
      ),
      MetricCard(
        title: 'Load',
        icon: Icons.home_outlined,
        accent: AppTheme.teal,
        value: r.outputActivePower?.toString() ?? '--',
        unit: 'W',
        rows: [
          MapEntry('Apparent', '${r.outputApparentPower ?? '--'} VA'),
          MapEntry('Load', '${_fmt(r.outputLoadPercent, digits: 0)} %'),
        ],
      ),
      MetricCard(
        title: 'Grid',
        icon: Icons.electrical_services,
        accent: r.gridConnected ? AppTheme.blue : AppTheme.grey,
        value: _fmt(r.gridVoltage),
        unit: 'V',
        rows: [
          MapEntry('Frequency', '${_fmt(r.gridFrequency)} Hz'),
          MapEntry('Status', r.gridConnected ? 'Connected' : 'Disconnected'),
        ],
      ),
      MetricCard(
        title: 'Temperature',
        icon: Icons.thermostat,
        accent: AppTheme.orange,
        value: r.inverterHeatSinkTemp?.toString() ?? '--',
        unit: '°C',
        rows: const [MapEntry('Heat sink', 'Inverter')],
      ),
      MetricCard(
        title: 'Mode',
        icon: Icons.bolt,
        accent: AppTheme.tealDark,
        value: r.modeName ?? r.mode ?? '--',
        rows: [MapEntry('Output', '${_fmt(r.outputVoltage)} V / ${_fmt(r.outputFrequency)} Hz')],
      ),
    ];
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.state});
  final DashboardState state;

  @override
  Widget build(BuildContext context) {
    final t = state.lastUpdated;
    final label = t == null
        ? 'Waiting for data...'
        : 'Last updated ${DateFormat.Hms().format(t)}';
    return Text(label, style: Theme.of(context).textTheme.bodySmall);
  }
}

class _NoDataYet extends StatelessWidget {
  const _NoDataYet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 40),
      child: Column(
        children: [
          Icon(Icons.satellite_alt_outlined, size: 40, color: Colors.black26),
          const SizedBox(height: 12),
          Text('No reading yet', style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'The backend hasn\'t heard from the device. Check it\'s powered, '
              'joined to WiFi (or still sitting in the InverterSetup portal), '
              'and that the API key above is set correctly.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.black54),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConnectionBadge extends StatelessWidget {
  const _ConnectionBadge({required this.status});
  final WsStatus status;

  @override
  Widget build(BuildContext context) {
    late Color c;
    late String label;
    switch (status) {
      case WsStatus.live:
        c = AppTheme.green;
        label = 'Live';
        break;
      case WsStatus.connecting:
        c = AppTheme.orange;
        label = 'Connecting';
        break;
      case WsStatus.offline:
        c = AppTheme.red;
        label = 'Offline';
        break;
    }
    return Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 13)),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.red.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber, color: AppTheme.red, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: const TextStyle(color: AppTheme.red, fontSize: 13))),
        ],
      ),
    );
  }
}
