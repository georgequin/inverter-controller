import 'package:flutter/material.dart';

/// Brand theme + shared status colors used across screens.
class AppTheme {
  AppTheme._();

  static const Color teal = Color(0xFF00897B);
  static const Color tealDark = Color(0xFF00695C);

  // Status colors (handoff colour coding).
  static const Color green = Color(0xFF43A047);
  static const Color orange = Color(0xFFFB8C00);
  static const Color red = Color(0xFFE53935);
  static const Color yellow = Color(0xFFF9A825);
  static const Color blue = Color(0xFF1E88E5);
  static const Color grey = Color(0xFF9E9E9E);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(seedColor: teal, brightness: Brightness.light);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF4F6F8),
      appBarTheme: const AppBarTheme(
        backgroundColor: teal,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
      ),
    );
  }

  /// Battery state-of-charge colour: >60 green, 30-60 orange, <30 red.
  static Color batteryColor(int? soc) {
    if (soc == null) return grey;
    if (soc > 60) return green;
    if (soc >= 30) return orange;
    return red;
  }
}
