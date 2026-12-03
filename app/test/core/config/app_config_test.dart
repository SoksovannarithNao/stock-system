import 'package:flutter_test/flutter_test.dart';
import 'package:stock_system/core/config/app_config.dart';

void main() {
  group('AppConfig.fromValues', () {
    test('accepts a dev HTTP URL and trims a trailing slash', () {
      final config = AppConfig.fromValues(
        environmentName: 'dev',
        apiBaseUrl: 'http://10.0.2.2:8080/',
      );

      expect(config.environment, AppEnvironment.dev);
      expect(config.apiBaseUrl, 'http://10.0.2.2:8080');
      expect(config.sentryDsn, isEmpty);
    });

    test('requires an API URL for staging and production', () {
      expect(
        () => AppConfig.fromValues(
          environmentName: 'staging',
          apiBaseUrl: '',
        ),
        throwsArgumentError,
      );
      expect(
        () => AppConfig.fromValues(
          environmentName: 'prod',
          apiBaseUrl: '   ',
        ),
        throwsArgumentError,
      );
    });

    test('requires HTTPS for staging and production', () {
      expect(
        () => AppConfig.fromValues(
          environmentName: 'staging',
          apiBaseUrl: 'http://staging.example.com',
        ),
        throwsArgumentError,
      );
      expect(
        () => AppConfig.fromValues(
          environmentName: 'prod',
          apiBaseUrl: 'http://api.example.com',
        ),
        throwsArgumentError,
      );

      final config = AppConfig.fromValues(
        environmentName: 'prod',
        apiBaseUrl: 'https://api.example.com',
      );
      expect(config.environment, AppEnvironment.prod);
    });

    test('rejects unknown environments', () {
      expect(
        () => AppConfig.fromValues(
          environmentName: 'qa',
          apiBaseUrl: 'https://qa.example.com',
        ),
        throwsArgumentError,
      );
    });

    test('accepts a full HTTPS Sentry DSN', () {
      final config = AppConfig.fromValues(
        environmentName: 'dev',
        apiBaseUrl: 'http://localhost:8080',
        sentryDsn: 'https://key@sentry.example.com/1',
      );
      expect(config.sentryDsn, 'https://key@sentry.example.com/1');

      final withSecret = AppConfig.fromValues(
        environmentName: 'dev',
        apiBaseUrl: 'http://localhost:8080',
        sentryDsn: 'https://key:secret@sentry.example.com/42',
      );
      expect(withSecret.sentryDsn, 'https://key:secret@sentry.example.com/42');
    });

    test('rejects an incomplete or insecure Sentry DSN', () {
      final invalid = [
        'http://key@sentry.example.com/1',
        'https://sentry.example.com/1',
        'https://key@sentry.example.com',
        'https://key@sentry.example.com/',
        'https://key@sentry.example.com/not-a-project',
        'https://@sentry.example.com/1',
      ];

      for (final dsn in invalid) {
        expect(
          () => AppConfig.fromValues(
            environmentName: 'dev',
            apiBaseUrl: 'http://localhost:8080',
            sentryDsn: dsn,
          ),
          throwsArgumentError,
          reason: 'should reject $dsn',
        );
      }
    });
  });

  test('fromEnvironment defaults to dev when no defines are supplied', () {
    final config = AppConfig.fromEnvironment();

    expect(config.environment, AppEnvironment.dev);
    expect(config.apiBaseUrl, 'http://10.0.2.2:8080');
  });
}
