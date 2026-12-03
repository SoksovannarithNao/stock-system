import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/app_config.dart';
import '../core/monitoring/crash_reporter.dart';
import '../data/bootstrap/app_seeder.dart';
import '../data/db/app_database.dart';
import '../features/auth/application/session_controller.dart';
import 'app.dart';
import 'bootstrap_failure_app.dart';
import 'providers.dart';

Future<void> bootstrap() async {
  final AppConfig config;
  try {
    config = AppConfig.fromEnvironment();
  } catch (error, stackTrace) {
    debugPrint('Invalid build configuration: $error\n$stackTrace');
    runApp(BootstrapFailureApp.config(message: '$error'));
    return;
  }

  try {
    await CrashReporter.init(config).timeout(const Duration(seconds: 5));
  } catch (error, stackTrace) {
    // Crash reporting is optional. A bad DSN must never block startup, and a
    // SDK that never finishes initializing must not hold the splash screen.
    debugPrint('Crash reporting disabled: $error\n$stackTrace');
  }

  AppDatabase? database;
  try {
    database = AppDatabase.open();
    await AppSeeder(database).ensureSeeded();
  } catch (error, stackTrace) {
    runApp(const BootstrapFailureApp());
    unawaited(_reportSafely(error, stackTrace));
    unawaited(_closeDatabase(database));
    return;
  }

  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(config),
      databaseProvider.overrideWithValue(database),
    ],
  );

  try {
    runApp(
      UncontrolledProviderScope(
        container: container,
        child: const StockSystemApp(),
      ),
    );

    await container.read(sessionControllerProvider.notifier).restore();
  } catch (error, stackTrace) {
    // Replace the screen before tearing down the container it is using. The
    // teardown waits for the next frame, after the old widget tree is detached,
    // so its providers are never read from a disposed container.
    runApp(const BootstrapFailureApp.startup());
    unawaited(_reportSafely(error, stackTrace));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        container.dispose();
      } catch (disposeError, disposeStackTrace) {
        debugPrint(
          'Failed to dispose the provider container: '
          '$disposeError\n$disposeStackTrace',
        );
      }
      unawaited(_closeDatabase(database));
    });
  }
}

Future<void> _reportSafely(Object error, StackTrace stackTrace) async {
  try {
    await CrashReporter.report(error, stackTrace);
  } catch (reportError, reportStackTrace) {
    debugPrint(
      'Failed to report the startup error: '
      '$reportError\n$reportStackTrace',
    );
  }
}

Future<void> _closeDatabase(AppDatabase? database) async {
  try {
    await database?.close();
  } catch (error, stackTrace) {
    debugPrint('Failed to close the local database: $error\n$stackTrace');
  }
}
