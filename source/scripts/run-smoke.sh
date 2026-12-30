#!/usr/bin/env bash
# Headless live smoke test: Qwen story -> HappyShrimp song -> Qwen-Image character/keyframe -> HappyWan video.
# Uses the existing local Bailian key from the login keychain (never printed).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NATIVE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$NATIVE_DIR"

if [ -z "${HAPPYSTUDIO_API_KEY:-}" ]; then
    HAPPYSTUDIO_API_KEY="$(security find-generic-password -s com.happy.studio -a bailian -w 2>/dev/null || true)"
fi
if [ -z "${HAPPYSTUDIO_API_KEY:-}" ]; then
    echo "Set HAPPYSTUDIO_API_KEY (Bailian API Key) before running the live smoke test." >&2
    exit 1
fi
export HAPPYSTUDIO_API_KEY

swift build --product happystudio-smoke >/dev/null
BIN_DIR="$(swift build --show-bin-path)"
exec "$BIN_DIR/happystudio-smoke" "$@"
