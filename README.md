# IslamMob admin panel

The panel, in Flutter web, where the founder manages the IslamMob phone app: settings, files and content. It talks only to the backend's API.

## Start it

1. In `IslamMob-backend`: put `ISLAMMOB_ADMIN_ORIGINS=http://localhost:8100` in its settings (`.env.example` has it), run `./scripts.sh create-admin` once, then `./scripts.sh start`.
2. Here: `bash scripts.sh start`, then open `http://localhost:8100` (not `127.0.0.1`).

`bash scripts.sh start` uses the development settings; `start prod` uses `config/prod.json`.

```bash
bash scripts.sh test    # widget tests, then the browser tests in Chrome
bash scripts.sh check   # analysis and build
```

## Rules

- No default environment. The panel stays blocked without `ENVIRONMENT` and `API`, or when the server's `/health` names another environment. It asks again before sign-in and before every change. Production and release builds need `https`.
- The token is in memory only, for 8 hours. Reloading signs out.
- Nothing loads from Google: `web/flutter_bootstrap.js`, and fonts from `assets/fonts/` (see its README). Start through `scripts.sh`: a bare `flutter run` has no letters.
- `config/dev.json` and `config/prod.json` hold addresses only, never keys: everything in a web app can be read by anyone.
- Flutter 3.35.3 through fvm: always `fvm flutter`.
- Branches: `dev` for development, `main` for production.
- The plan is in `docs/plan.md`.

## Adding a page

Add it to `panelSections` in `lib/frame.dart`.

- Load with `LoadView` (loading, empty, error, Retry).
- A page opened on top of the frame puts `SignOutButton` in its title bar.
- Read with `api.get`, change with `api.change`. It confirms the server first and never repeats a change by itself. Show `ApiError.message` when it fails, and keep the typed text in the page's state.
- Text that can be Arabic takes its direction from its `language`, or from `directionOf`.
- Ask once more with `askToConfirm`, its title from `whereFor`. A page with typed input sits in a `LeaveGuard` (`lib/quran_parts.dart`); its `SignOutButton` then asks too.
- Send a file with `api.upload`. The founder picks it through `pickFile`, which must be called straight from the click.
