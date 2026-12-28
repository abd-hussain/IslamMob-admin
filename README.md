# IslamMob admin panel

The panel, in Flutter web, where the founder manages the IslamMob phone app: settings, files and content. It talks only to the backend's API.

```bash
fvm flutter run -d chrome --web-port 8100 --dart-define-from-file=config/dev.json
```

```bash
fvm flutter test
fvm flutter test --platform chrome test/server_environment_web_test.dart
```

- No default environment. The panel stays blocked without `ENVIRONMENT` and `API`, or when the server's `/health` names another environment. Production and release builds need `https`.
- The plan is in `docs/plan.md`.
- Flutter 3.35.3 through fvm: always `fvm flutter`.
- `config/dev.json` and `config/prod.json` hold addresses only, never keys: everything in a web app can be read by anyone.
- Branches: `dev` for development, `main` for production.
