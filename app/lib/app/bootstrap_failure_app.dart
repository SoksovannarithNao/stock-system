import 'package:flutter/material.dart';

import 'theme/app_theme.dart';

enum _FailureStage { database, configuration, startup }

/// Shown when the app cannot start. Localization may not be available yet, so
/// this screen stays in English.
class BootstrapFailureApp extends StatelessWidget {
  const BootstrapFailureApp({super.key})
      : configMessage = null,
        _stage = _FailureStage.database;

  /// Shown when compile-time configuration is invalid, so the message points
  /// at the build rather than blaming the local database.
  const BootstrapFailureApp.config({
    super.key,
    required String message,
  })  : configMessage = message,
        _stage = _FailureStage.configuration;

  /// Shown when an unexpected error happens after the database opened.
  const BootstrapFailureApp.startup({super.key})
      : configMessage = null,
        _stage = _FailureStage.startup;

  final String? configMessage;
  final _FailureStage _stage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final (icon, title, body) = switch (_stage) {
      _FailureStage.configuration => (
          Icons.settings_outlined,
          'Stock System is not configured',
          'This build is missing valid configuration. Rebuild with a valid '
              'API_BASE_URL.\n\n$configMessage',
        ),
      _FailureStage.startup => (
          Icons.warning_amber_outlined,
          'Stock System could not finish starting',
          'The app hit an unexpected error while starting. Restart the app; '
              'your local data on this device has not been uploaded anywhere.',
        ),
      _FailureStage.database => (
          Icons.storage_outlined,
          'Stock System could not start',
          'The local database could not be opened. Restart the app; your data '
              'on this device has not been uploaded anywhere.',
        ),
    };

    return MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 48),
                const SizedBox(height: 16),
                Text(
                  title,
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
