import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';
import 'core/router/home_shell.dart';

class InverterMonitorApp extends StatelessWidget {
  const InverterMonitorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Inverter Monitor',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const HomeShell(),
    );
  }
}
