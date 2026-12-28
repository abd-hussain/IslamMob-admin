# Remove the default environment (not applied yet)

In `lib/main.dart`, replace the `environment` constant with:

```dart
/// Which environment this panel manages: it must always be clear on every page.
const environment = String.fromEnvironment('ENVIRONMENT');

/// No default. Without a chosen environment this line stops the build
/// (division by zero): add --dart-define-from-file=config/dev.json or prod.json.
const chooseEnvironmentWithDartDefineFromFile =
    1 ~/ (environment == 'development' || environment == 'production' ? 1 : 0);
```

Tests then need the setting too:

- `.github/workflows/check.yml`: `flutter test --dart-define-from-file=config/dev.json`
- `README.md`: `fvm flutter test --dart-define-from-file=config/dev.json`

Not tried. Check all three before keeping it:

1. `fvm flutter build web` without the setting fails and names the line above.
2. The same with `config/dev.json` passes, and so do the tests.
3. `fvm flutter analyze` is clean.

If any of these fails, show a blocking "No environment chosen" screen at start instead, with a widget test.
