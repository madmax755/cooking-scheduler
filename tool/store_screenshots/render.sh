#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../.."
tool="$PWD/tool/store_screenshots"
if [[ ! -f .dart_tool/package_config.json ]]; then
  flutter pub get
fi
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

"${CC:-cc}" -shared -fPIC -Wall -Wextra -o "$work/clock.so" "$tool/clock.c" -ldl
export TZ=UTC
export SIMMER_CAPTURE_DIR="$work/raw"

capture() {
  LD_PRELOAD="$work/clock.so${LD_PRELOAD:+:$LD_PRELOAD}" \
    SIMMER_CAPTURE_RUNNING="$1" \
    SIMMER_CAPTURE_EPOCH="$(date -u -d "$2" +%s)" \
    flutter test --no-pub --concurrency=1 --reporter=expanded "$tool/capture_test.dart"
}

capture 0 '2026-11-22 16:02:00'
capture 1 '2026-11-22 16:48:18'
uv run --no-project --python 3.12 --with 'Pillow==12.0.0' \
  python "$tool/compose.py" "$SIMMER_CAPTURE_DIR" "$PWD/store/screenshots"
