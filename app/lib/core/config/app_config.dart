import 'package:flutter/foundation.dart';

/// Runtime environments. Selected at build time with
/// `--dart-define=APP_ENV=dev|staging|prod`.
enum AppEnvironment {
  dev,
  staging,
  prod;

  static AppEnvironment parse(String value) {
    return switch (value.trim().toLowerCase()) {
      'dev' => AppEnvironment.dev,
      'staging' => AppEnvironment.staging,
      'prod' => AppEnvironment.prod,
      _ => throw ArgumentError.value(
          value,
          'APP_ENV',
          'Expected one of: dev, staging, prod.',
        ),
    };
  }

  /// Only dev may fall back to a local emulator URL. Staging and production
  /// must be given an explicit `--dart-define=API_BASE_URL=...`.
  String get defaultApiBaseUrl => switch (this) {
        AppEnvironment.dev => 'http://10.0.2.2:8080',
        AppEnvironment.staging || AppEnvironment.prod => '',
      };
}

/// Validated, compile-time configuration.
///
/// Secrets are never committed: only public client settings (API URL, Sentry
/// DSN) are injected with `--dart-define`.
@immutable
class AppConfig {
  const AppConfig._({
    required this.environment,
    required this.apiBaseUrl,
    required this.sentryDsn,
  });

  factory AppConfig.fromEnvironment() {
    const environmentName =
        String.fromEnvironment('APP_ENV', defaultValue: 'dev');
    const providedApiBaseUrl = String.fromEnvironment('API_BASE_URL');
    const sentryDsn = String.fromEnvironment('SENTRY_DSN');

    final environment = AppEnvironment.parse(environmentName);
    return AppConfig.fromValues(
      environmentName: environment.name,
      apiBaseUrl: providedApiBaseUrl.isEmpty
          ? environment.defaultApiBaseUrl
          : providedApiBaseUrl,
      sentryDsn: sentryDsn,
    );
  }

  @visibleForTesting
  factory AppConfig.fromValues({
    required String environmentName,
    required String apiBaseUrl,
    String sentryDsn = '',
  }) {
    final environment = AppEnvironment.parse(environmentName);
    final trimmedApiBaseUrl = apiBaseUrl.trim();

    if (trimmedApiBaseUrl.isEmpty) {
      throw ArgumentError.notNull('API_BASE_URL');
    }

    final apiUri = Uri.tryParse(trimmedApiBaseUrl);
    if (apiUri == null || !apiUri.hasScheme || apiUri.host.isEmpty) {
      throw ArgumentError.value(
        apiBaseUrl,
        'API_BASE_URL',
        'Expected an absolute URL.',
      );
    }

    if (environment == AppEnvironment.dev) {
      if (apiUri.scheme != 'http' && apiUri.scheme != 'https') {
        throw ArgumentError.value(
          apiBaseUrl,
          'API_BASE_URL',
          'Dev accepts only http or https.',
        );
      }
    } else if (apiUri.scheme != 'https') {
      throw ArgumentError.value(
        apiBaseUrl,
        'API_BASE_URL',
        '${environment.name} requires HTTPS.',
      );
    }

    final trimmedSentryDsn = sentryDsn.trim();
    if (trimmedSentryDsn.isNotEmpty) {
      final sentryUri = Uri.tryParse(trimmedSentryDsn);
      final sentryKey = sentryUri?.userInfo.split(':').first.trim();
      final projectSegments = sentryUri == null
          ? const <String>[]
          : sentryUri.pathSegments
              .where((segment) => segment.isNotEmpty)
              .toList();
      final projectId = projectSegments.isEmpty ? null : projectSegments.last;

      if (sentryUri == null ||
          sentryUri.scheme != 'https' ||
          sentryUri.host.isEmpty ||
          sentryKey == null ||
          sentryKey.isEmpty ||
          projectId == null ||
          !RegExp(r'^\d+$').hasMatch(projectId)) {
        throw ArgumentError.value(
          sentryDsn,
          'SENTRY_DSN',
          'Expected a Sentry DSN like '
              'https://<key>@<host>/<project-id>.',
        );
      }
    }

    return AppConfig._(
      environment: environment,
      apiBaseUrl: trimmedApiBaseUrl.endsWith('/')
          ? trimmedApiBaseUrl.substring(0, trimmedApiBaseUrl.length - 1)
          : trimmedApiBaseUrl,
      sentryDsn: trimmedSentryDsn,
    );
  }

  final AppEnvironment environment;
  final String apiBaseUrl;
  final String sentryDsn;
}
