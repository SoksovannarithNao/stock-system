import 'package:flutter/material.dart';

/// App-wide light and dark themes.
class AppTheme {
  AppTheme._();

  static const Color _seed = Colors.deepPurple;

  static final ThemeData light = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: _seed),
  );

  static final ThemeData dark = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.dark,
    ),
  );
}
