# Stock System — Flutter app

Offline-first inventory and stock management app. Product and architecture docs live in [`../docs`](../docs).

## Requirements

- Flutter stable (3.22+, Dart 3.4+)
- Android SDK (Android is the first target platform)

## Run

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # Drift code generation
flutter run
```

## Checks

```bash
dart format .
flutter analyze
flutter test
```

## Build a debug APK

```bash
flutter build apk --debug
```

## Layout

```text
lib/
├── main.dart        # entry point
├── app/             # app shell, theme
├── core/            # errors, logging, constants, extensions
├── features/        # one folder per feature (auth, dashboard, products, stock, ...)
└── shared/          # reusable widgets and helpers
```
