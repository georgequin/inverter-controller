import 'dart:async';
import 'package:flutter/material.dart';

import '../../../../core/models/inverter_reading.dart';
import '../../../../core/theme/app_theme.dart';

enum _Level { good, warn, bad, unknown }

class _Row {
  const _Row(this.icon, this.label, this.status, this.level, [this.detail]);
  final IconData icon;
  final String label;
  final String status;
  final _Level level;
  final String? detail;
}

/// "What's actually connected" panel: node reachability, the RS232 link to
/// the inverter, and what the inverter itself is reporting for grid /
/// battery / solar. Ticks on its own so "online / stale / offline" stays
/// accurate even while no new reading arrives.
class SystemStatusPanel extends StatefulWidget {
  const SystemStatusPanel({super.key, required this.reading});
  final InverterReading? reading;

  @override
  State<SystemStatusPanel> createState() => _SystemStatusPanelState();
}

class _SystemStatusPanelState extends State<SystemStatusPanel> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Firmware posts every 10s; five is plenty to keep "Xs ago" honest
    // and catch the online -> stale -> offline transitions promptly.
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Color _color(_Level l) {
    switch (l) {
      case _Level.good:
        return AppTheme.green;
      case _Level.warn:
        return AppTheme.orange;
      case _Level.bad:
        return AppTheme.red;
      case _Level.unknown:
        return AppTheme.grey;
    }
  }

  String _ago(Duration d) {
    if (d.inSeconds < 60) return '${d.inSeconds}s ago';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    return '${d.inHours}h ago';
  }

  List<_Row> _rows() {
    final r = widget.reading;
    if (r == null || r.timestamp == null) {
      return [
        _Row(Icons.router, 'Node', 'No data yet', _Level.unknown,
            'Nothing received from the device yet'),
        _Row(Icons.cable, 'Inverter link', 'Unknown', _Level.unknown),
        _Row(Icons.electrical_services, 'Grid', 'Unknown', _Level.unknown),
        _Row(Icons.battery_charging_full, 'Battery', 'Unknown', _Level.unknown),
        _Row(Icons.wb_sunny, 'Solar', 'Unknown', _Level.unknown),
      ];
    }

    final age = r.ageFrom(DateTime.now());
    final agoText = age == null ? '' : _ago(age);
    final _Level nodeLevel;
    final String nodeStatus;
    if (age == null || age.inSeconds > 60) {
      nodeLevel = _Level.bad;
      nodeStatus = 'Offline${age != null ? ' · $agoText' : ''}';
    } else if (age.inSeconds > 25) {
      nodeLevel = _Level.warn;
      nodeStatus = 'Stale · $agoText';
    } else {
      nodeLevel = _Level.good;
      nodeStatus = 'Online · $agoText';
    }

    if (!r.linkOk) {
      return [
        _Row(Icons.router, 'Node', nodeStatus, nodeLevel),
        _Row(Icons.cable, 'Inverter link', 'Down', _Level.bad,
            'Device is up but can\'t read the inverter — check RS232 wiring / MAX3232'),
        _Row(Icons.electrical_services, 'Grid', 'Unknown', _Level.unknown, 'Link is down'),
        _Row(Icons.battery_charging_full, 'Battery', 'Unknown', _Level.unknown, 'Link is down'),
        _Row(Icons.wb_sunny, 'Solar', 'Unknown', _Level.unknown, 'Link is down'),
      ];
    }

    return [
      _Row(Icons.router, 'Node', nodeStatus, nodeLevel),
      _Row(Icons.cable, 'Inverter link', 'OK', _Level.good),
      _Row(
        Icons.electrical_services,
        'Grid',
        r.gridConnected ? 'Connected' : 'Not present',
        r.gridConnected ? _Level.good : _Level.warn,
      ),
      _Row(
        Icons.battery_charging_full,
        'Battery',
        r.batteryConnected ? '${r.batteryVoltage!.toStringAsFixed(1)} V' : 'No reading',
        r.batteryConnected ? _Level.good : _Level.warn,
      ),
      _Row(
        Icons.wb_sunny,
        'Solar',
        r.pvProducing ? 'Producing' : 'Idle',
        r.pvProducing ? _Level.good : _Level.unknown,
        r.pvProducing ? null : 'No output right now — could be no sun, or no panel wired',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('System status',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            for (final row in _rows())
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Icon(row.icon, size: 18, color: _color(row.level)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(row.label, style: theme.textTheme.bodyMedium),
                          if (row.detail != null)
                            Text(row.detail!,
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(color: Colors.black54)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: _color(row.level).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        row.status,
                        style: theme.textTheme.labelMedium
                            ?.copyWith(color: _color(row.level), fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
