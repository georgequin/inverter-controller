import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/models/inverter_reading.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../cubit/history_cubit.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => HistoryCubit(getIt<ApiClient>())..load(),
      child: const _HistoryView(),
    );
  }
}

class _HistoryView extends StatelessWidget {
  const _HistoryView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: BlocBuilder<HistoryCubit, HistoryState>(
        builder: (context, state) {
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: SegmentedButton<HistoryRange>(
                  segments: HistoryRange.values
                      .map((r) => ButtonSegment(value: r, label: Text(r.label)))
                      .toList(),
                  selected: {state.range},
                  onSelectionChanged: (s) => context.read<HistoryCubit>().load(s.first),
                ),
              ),
              if (state.error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(state.error!, style: const TextStyle(color: AppTheme.red)),
                ),
              Expanded(
                child: state.loading
                    ? const Center(child: CircularProgressIndicator())
                    : state.readings.isEmpty
                        ? const Center(child: Text('No data for this range'))
                        : ListView(
                            padding: const EdgeInsets.all(12),
                            children: [
                              _ChartCard(
                                title: 'Battery SOC (%)',
                                color: AppTheme.green,
                                readings: state.readings,
                                range: state.range,
                                selector: (r) => r.batteryCapacity?.toDouble(),
                                minY: 0,
                                maxY: 100,
                              ),
                              _ChartCard(
                                title: 'PV Power (W)',
                                color: AppTheme.yellow,
                                readings: state.readings,
                                range: state.range,
                                selector: (r) => r.pvInputPower,
                              ),
                              _ChartCard(
                                title: 'Load Power (W)',
                                color: AppTheme.teal,
                                readings: state.readings,
                                range: state.range,
                                selector: (r) => r.outputActivePower?.toDouble(),
                              ),
                            ],
                          ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.color,
    required this.readings,
    required this.range,
    required this.selector,
    this.minY,
    this.maxY,
  });

  final String title;
  final Color color;
  final List<InverterReading> readings;
  final HistoryRange range;
  final double? Function(InverterReading) selector;
  final double? minY;
  final double? maxY;

  @override
  Widget build(BuildContext context) {
    final spots = <FlSpot>[];
    for (var i = 0; i < readings.length; i++) {
      final y = selector(readings[i]);
      if (y != null) spots.add(FlSpot(i.toDouble(), y));
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            SizedBox(
              height: 180,
              child: spots.isEmpty
                  ? const Center(child: Text('No samples'))
                  : LineChart(
                      LineChartData(
                        minY: minY,
                        maxY: maxY,
                        gridData: const FlGridData(show: true, drawVerticalLine: false),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 40,
                              getTitlesWidget: (v, meta) => Text(
                                v.toStringAsFixed(0),
                                style: const TextStyle(fontSize: 10, color: Colors.black54),
                              ),
                            ),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 22,
                              interval: (readings.length / 4).clamp(1, double.infinity).toDouble(),
                              getTitlesWidget: (v, meta) => _bottomLabel(v.toInt()),
                            ),
                          ),
                        ),
                        lineTouchData: const LineTouchData(enabled: true),
                        lineBarsData: [
                          LineChartBarData(
                            spots: spots,
                            isCurved: true,
                            color: color,
                            barWidth: 2,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(show: true, color: color.withOpacity(0.14)),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomLabel(int index) {
    if (index < 0 || index >= readings.length) return const SizedBox.shrink();
    final ts = readings[index].timestamp;
    if (ts == null) return const SizedBox.shrink();
    final fmt = range == HistoryRange.today ? DateFormat.Hm() : DateFormat.Md();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(fmt.format(ts.toLocal()),
          style: const TextStyle(fontSize: 9, color: Colors.black54)),
    );
  }
}
