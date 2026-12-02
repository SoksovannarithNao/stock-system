import 'package:flutter/material.dart';

import 'app/app.dart';
import 'app/theme.dart';
import 'core/core.dart';

void main() {
  runApp(const StockSystemApp());
}

class StockSystemApp extends StatelessWidget {
  const StockSystemApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      home: const AppShell(),
    );
  }
}
