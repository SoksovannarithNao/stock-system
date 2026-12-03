import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../config/app_config.dart';

/// Crash reporting is wired but disabled unless a Sentry DSN is provided with
/// `--dart-define=SENTRY_DSN=https://...`.
abstract final class CrashReporter {
  static bool _enabled = false;

  static Future<void> init(AppConfig config) async {
    if (config.sentryDsn.isEmpty) {
      return;
    }

    await SentryFlutter.init(
      (options) {
        options
          ..dsn = config.sentryDsn
          ..environment = config.environment.name
          ..sendDefaultPii = false
          ..attachScreenshot = false
          ..tracesSampleRate = 0.0;
      },
    );
    _enabled = true;
  }

  static Future<void> report(
    Object error,
    StackTrace stackTrace,
  ) async {
    if (!_enabled) {
      debugPrint('Unhandled error: $error');
      return;
    }

    await Sentry.captureException(error, stackTrace: stackTrace);
  }
}
