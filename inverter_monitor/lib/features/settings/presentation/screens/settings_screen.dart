import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/config/config_service.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/ws_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../cubit/settings_cubit.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) =>
          SettingsCubit(getIt<ConfigService>(), getIt<ApiClient>(), getIt<WsClient>())
            ..loadCommandHistory(),
      child: const _SettingsView(),
    );
  }
}

class _SettingsView extends StatefulWidget {
  const _SettingsView();

  @override
  State<_SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<_SettingsView> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _keyCtrl;
  final _chargeCtrl = TextEditingController();

  String _outputPriority = 'SBU';
  String _chargerPriority = 'SOLAR_FIRST';

  @override
  void initState() {
    super.initState();
    final s = context.read<SettingsCubit>().state;
    _urlCtrl = TextEditingController(text: s.baseUrl);
    _keyCtrl = TextEditingController(text: s.apiKey);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _keyCtrl.dispose();
    _chargeCtrl.dispose();
    super.dispose();
  }

  Future<bool> _confirm(String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm change'),
        content: Text('Send this to the inverter?\n\n$action'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send')),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Control')),
      body: BlocConsumer<SettingsCubit, SettingsState>(
        listenWhen: (a, b) => a.message != b.message && b.message != null,
        listener: (context, state) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(state.message!)));
        },
        builder: (context, state) {
          final cubit = context.read<SettingsCubit>();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _sectionTitle('Server connection'),
              TextField(
                controller: _urlCtrl,
                decoration: const InputDecoration(labelText: 'Backend URL', hintText: 'https://your-server'),
                keyboardType: TextInputType.url,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _keyCtrl,
                decoration: const InputDecoration(labelText: 'API key (x-api-key)'),
                obscureText: true,
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: () => cubit.saveConnection(baseUrl: _urlCtrl.text, apiKey: _keyCtrl.text),
                  icon: const Icon(Icons.save),
                  label: const Text('Save & reconnect'),
                ),
              ),

              const Divider(height: 32),
              _sectionTitle('Inverter control'),
              _warning(),

              const SizedBox(height: 8),
              _dropdownRow<String>(
                label: 'Output source priority',
                value: _outputPriority,
                items: const {
                  'UTILITY': 'Utility first',
                  'SOLAR': 'Solar first',
                  'SBU': 'Solar / Battery / Utility',
                },
                onChanged: (v) => setState(() => _outputPriority = v),
                onApply: state.sending
                    ? null
                    : () async {
                        if (await _confirm('Output priority = $_outputPriority')) {
                          cubit.sendCommand(type: 'output-priority', params: {'value': _outputPriority});
                        }
                      },
              ),

              const SizedBox(height: 12),
              _dropdownRow<String>(
                label: 'Charger priority',
                value: _chargerPriority,
                items: const {
                  'UTILITY_FIRST': 'Utility first',
                  'SOLAR_FIRST': 'Solar first',
                  'SOLAR_AND_UTILITY': 'Solar + Utility',
                  'SOLAR_ONLY': 'Solar only',
                },
                onChanged: (v) => setState(() => _chargerPriority = v),
                onApply: state.sending
                    ? null
                    : () async {
                        if (await _confirm('Charger priority = $_chargerPriority')) {
                          cubit.sendCommand(type: 'charger-priority', params: {'value': _chargerPriority});
                        }
                      },
              ),

              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _chargeCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Max charge current (A)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: state.sending
                        ? null
                        : () async {
                            final amps = int.tryParse(_chargeCtrl.text);
                            if (amps == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Enter a whole number of amps')),
                              );
                              return;
                            }
                            if (await _confirm('Max charge current = $amps A')) {
                              cubit.sendCommand(type: 'max-charge-current', params: {'amps': amps});
                            }
                          },
                    child: const Text('Apply'),
                  ),
                ],
              ),

              const Divider(height: 32),
              _sectionTitle('Recent commands'),
              if (state.commands.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('No commands yet', style: TextStyle(color: Colors.black54)),
                )
              else
                ...state.commands.map(_commandTile),
            ],
          );
        },
      ),
    );
  }

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      );

  Widget _warning() => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppTheme.orange.withOpacity(0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Row(
          children: [
            Icon(Icons.info_outline, size: 18, color: AppTheme.orange),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Changes are queued and applied by the inverter on the next device cycle. '
                'Battery/charge values are range-checked, but confirm settings for your unit.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      );

  Widget _dropdownRow<T>({
    required String label,
    required T value,
    required Map<T, String> items,
    required ValueChanged<T> onChanged,
    required VoidCallback? onApply,
  }) {
    return Row(
      children: [
        Expanded(
          child: InputDecorator(
            decoration: InputDecoration(labelText: label, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                isExpanded: true,
                value: value,
                items: items.entries
                    .map((e) => DropdownMenuItem<T>(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) { if (v != null) onChanged(v); },
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        FilledButton(onPressed: onApply, child: const Text('Apply')),
      ],
    );
  }

  Widget _commandTile(Map<String, dynamic> c) {
    final status = (c['status'] ?? 'PENDING').toString();
    final color = switch (status) {
      'ACK' => AppTheme.green,
      'NAK' || 'FAILED' || 'EXPIRED' => AppTheme.red,
      'SENT' => AppTheme.blue,
      _ => AppTheme.orange,
    };
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.terminal, color: color, size: 20),
      title: Text('${c['rawCommand'] ?? c['type']}'),
      subtitle: Text('${c['type']}'),
      trailing: Text(status, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
    );
  }
}
