#!/usr/bin/env bash
# Opens the built Happy Studio app with the local Bailian key injected via env (no keychain prompt).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NATIVE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP="${HAPPYSTUDIO_APP:-$NATIVE_DIR/build/Happy Studio.app}"
BIN="$APP/Contents/MacOS/HappyStudio"

if [ ! -x "$BIN" ]; then
    echo "App not built yet. Run: bash $SCRIPT_DIR/build-app.sh" >&2
    exit 1
fi

if [ -z "${HAPPYSTUDIO_API_KEY:-}" ]; then
    # Optional: read the key saved by the app (Keychain service com.happy.studio, account bailian)
    HAPPYSTUDIO_API_KEY="$(security find-generic-password -s com.happy.studio -a bailian -w 2>/dev/null || true)"
fi
if [ -n "${HAPPYSTUDIO_API_KEY:-}" ]; then export HAPPYSTUDIO_API_KEY; fi

nohup "$BIN" >/dev/null 2>&1 &
echo "Happy Studio launched (pid $!)."
