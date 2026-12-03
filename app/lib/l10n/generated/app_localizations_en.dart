import 'app_localizations.dart';

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Stock System';

  @override
  String get homeSubtitle =>
      'Your stock ledger lives on this device. Sync arrives later.';

  @override
  String get phaseLabel => 'PHASE 1';

  @override
  String get businessLabel => 'Business';

  @override
  String get defaultLocationLabel => 'Default location';

  @override
  String get productsLabel => 'Products';

  @override
  String get databaseReady => 'Local database ready';

  @override
  String get notAvailable => 'Not set';

  @override
  String get foundationNote =>
      'Foundation build: theme, navigation, local database, and secure session skeleton. Product screens arrive in Phase 2.';

  @override
  String get emptyTitle => 'No local data yet';

  @override
  String get emptyBody =>
      'The local database is empty. Restart the app to run setup again.';

  @override
  String get loadError => 'Could not load local data.';

  @override
  String get retry => 'Retry';

  @override
  String get notFoundTitle => 'Page not found';

  @override
  String get notFoundBody => 'That screen does not exist.';

  @override
  String get backToHome => 'Back to home';
}
