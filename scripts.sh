#!/bin/bash
# bash scripts.sh start [dev|prod] | test | check | fonts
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

case "${1:-}" in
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
  *) echo "bash scripts.sh start [dev|prod]   or   test   or   check   or   fonts"; exit 1 ;;
esac
