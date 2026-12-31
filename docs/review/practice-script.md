# The practice command, for the check

`IslamMob-admin/scripts.sh`, whole and unchanged. `test/practice_script_copy_test.dart` fails if the block below differs from it by one byte.

The command is `bash scripts.sh practice` (lines 30-47). The Arabic check used this command with the real backend and a fresh practice database. Read only: don't run it on real data.

## What `practice` runs, in order

| Command | What it does | Relies on |
|---|---|---|
| `set -e`, `cd "$(dirname "$0")"` | Stops at a failure; works from the script's own folder | - |
| `[ -f "$backend/scripts.sh" ]` | Stops if the backend is not next to this folder | `../IslamMob-backend/scripts.sh` |
| `nothing_on_8000` (`curl`) | Goes on only if nobody listens (curl code 7) | Port 8000, address `/health` |
| `export` (six lines) | Practice settings. They win over the backend's `.env` | `app/settings.py` reads the five `ISLAMMOB_` ones; `scripts.sh start` reads `PORT`. 8100 is the panel's port |
| `mkdir -p`, two `echo` | Makes `~/IslamMob-trial` and says this is practice | `ISLAMMOB_DATABASE_URL`, `ISLAMMOB_FILES_DIR` |
| `bash "$backend/scripts.sh" create-admin` | **Asks for an email and a password** (12 characters or more, typed twice) | `python -m app.manage create-admin`. **Python 3.11 or newer**; internet the first time, for packages |
| `nothing_on_8000` again | The same check, after the typing | Port 8000 |
| `exec bash "$backend/scripts.sh" start` | Updates the tables and starts the server | `app.manage migrate`, then `uvicorn app.main:app` on `PORT`. **Python 3.11 or newer** |

The backend's lines are quoted in `IslamMob-backend/docs/admin-practice.md`.

## `scripts.sh`

```bash
#!/bin/bash
# bash scripts.sh start [dev|prod] | practice | test | check | fonts
set -e
cd "$(dirname "$0")"
# GitHub has no fvm, and sets FLUTTER=flutter with the same pinned version.
FLUTTER=${FLUTTER:-fvm flutter}

# The letters come with Flutter itself, so the browser never asks Google for them.
fonts() {
  $FLUTTER pub get
  local sdk weight
  sdk=$(sed -n 's|.*"flutterRoot": *"file://\([^"]*\)".*|\1|p' .dart_tool/package_config.json)
  for weight in Regular Medium Bold; do
    cp "$sdk/bin/cache/artifacts/material_fonts/Roboto-$weight.ttf" assets/fonts/
  done
}

# The panel talks to whatever is on port 8000. A server already there is probably
# the one with your development data, so the practice stops.
nothing_on_8000() {
  local code=0
  curl --silent --output /dev/null --noproxy '*' --max-time 3 http://localhost:8000/health || code=$?
  # 7 is curl's "nobody is listening". Anything else is not safe to go on with.
  [ "$code" = 7 ] && return
  echo "A server may already be running. Stop it (Ctrl+C in its window), then try again."
  exit 1
}

case "${1:-}" in
  practice)  # a throwaway server for made-up files, never your development data
    backend=../IslamMob-backend
    [ -f "$backend/scripts.sh" ] || { echo "Cannot find IslamMob-backend next to IslamMob-admin."; exit 1; }
    nothing_on_8000
    # Set here, for this command only: nothing to type, and nothing stays in the window.
    # They win over the backend's .env file.
    export ISLAMMOB_ENVIRONMENT=development
    export ISLAMMOB_DATABASE_URL="sqlite:///$HOME/IslamMob-trial/trial_dev"
    export ISLAMMOB_FILES_DIR="$HOME/IslamMob-trial/files_dev"
    export ISLAMMOB_ADMIN_ORIGINS=http://localhost:8100
    export ISLAMMOB_PUBLIC_URL=http://localhost:8000
    export PORT=8000
    mkdir -p "$HOME/IslamMob-trial"
    echo "PRACTICE server. Its data is only in $HOME/IslamMob-trial."
    echo "Make a practice sign-in: a made-up email and password, not your usual ones."
    bash "$backend/scripts.sh" create-admin
    nothing_on_8000  # again: typing takes a while
    exec bash "$backend/scripts.sh" start ;;
  start)
    config="config/${2:-dev}.json"
    [ -f "$config" ] || { echo "No $config. Use dev or prod."; exit 1; }
    fonts
    echo "Open http://localhost:8100 when the server says it is ready."
    # --profile, not --release: a release build refuses the plain http of development.
    exec $FLUTTER run -d web-server --web-hostname localhost --web-port 8100 --profile \
      --dart-define-from-file="$config" ;;
  test)
    $FLUTTER test
    # The input rules again: a browser does not read JSON numbers as tests do.
    $FLUTTER test --platform chrome test/transport_web_test.dart test/quran_rules_test.dart ;;
  check)  # analysis, then a build
    fonts
    $FLUTTER analyze
    $FLUTTER build web --no-web-resources-cdn --dart-define-from-file=config/dev.json ;;
  fonts) fonts ;;
  *) echo "bash scripts.sh start [dev|prod]   or   practice   or   test   or   check   or   fonts"; exit 1 ;;
esac
```
