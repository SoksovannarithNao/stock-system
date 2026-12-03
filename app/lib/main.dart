import 'dart:async';

import 'package:flutter/material.dart';

import 'app/bootstrap.dart';
import 'core/monitoring/crash_reporter.dart';

void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      await bootstrap();
    },
    (error, stackTrace) {
      unawaited(CrashReporter.report(error, stackTrace));
    },
  );
}
