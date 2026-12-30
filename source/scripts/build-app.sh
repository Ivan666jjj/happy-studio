#!/usr/bin/env bash
# Builds the local macOS Happy Studio app into studio-native/build (no background windows, no network needed).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NATIVE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BASE_DIR="$(cd "$NATIVE_DIR/.." && pwd)"
EXEC_NAME="HappyStudio"
OUT_DIR="$NATIVE_DIR/build"
APP="$OUT_DIR/Happy Studio.app"

echo "==> Building release binary"
cd "$NATIVE_DIR"
swift build -c release --product HappyStudio
BIN_DIR="$(swift build -c release --show-bin-path)"
BIN="$BIN_DIR/$EXEC_NAME"
if [ ! -x "$BIN" ]; then
    echo "error: built binary not found at $BIN" >&2
    exit 1
fi

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/happy-studio-build.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
STAGE_APP="$STAGE/Happy Studio.app"

echo "==> Assembling $STAGE_APP"
mkdir -p "$STAGE_APP/Contents/MacOS" "$STAGE_APP/Contents/Resources"
cp "$BIN" "$STAGE_APP/Contents/MacOS/$EXEC_NAME"
chmod 755 "$STAGE_APP/Contents/MacOS/$EXEC_NAME"
cp "$NATIVE_DIR/Resources/Info.plist" "$STAGE_APP/Contents/Info.plist"
printf 'APPL????' > "$STAGE_APP/Contents/PkgInfo"

ICON_SRC="${ICON_PATH:-$NATIVE_DIR/build/studio-icon.icns}"
if [ ! -f "$ICON_SRC" ]; then
    ICON_SRC="$BASE_DIR/build/icon.icns"
fi
if [ -f "$ICON_SRC" ]; then
    cp "$ICON_SRC" "$STAGE_APP/Contents/Resources/AppIcon.icns"
fi

FFMPEG_SRC="${HAPPYSTUDIO_FFMPEG_SRC:-$NATIVE_DIR/vendor/ffmpeg/ffmpeg}"
if [ -f "$FFMPEG_SRC" ]; then
    mkdir -p "$STAGE_APP/Contents/Resources/bin"
    cp "$FFMPEG_SRC" "$STAGE_APP/Contents/Resources/bin/ffmpeg"
    chmod 755 "$STAGE_APP/Contents/Resources/bin/ffmpeg"
else
    echo "warning: bundled ffmpeg not found at $FFMPEG_SRC" >&2
fi

xattr -cr "$STAGE_APP" 2>/dev/null || true
xattr -d com.apple.FinderInfo "$STAGE_APP" 2>/dev/null || true
xattr -d "com.apple.fileprovider.fpfs#P" "$STAGE_APP" 2>/dev/null || true
echo "==> Ad-hoc signing"
codesign --force --deep --sign - "$STAGE_APP"
codesign --verify --deep --strict --verbose=2 "$STAGE_APP"

mkdir -p "$OUT_DIR"
echo "==> Installing $APP"
rm -rf "$APP"
ditto "$STAGE_APP" "$APP"
verified=0
for _ in 1 2 3 4 5 6 7 8 9 10; do
    xattr -cr "$APP" 2>/dev/null || true
    xattr -d com.apple.FinderInfo "$APP" 2>/dev/null || true
    xattr -d "com.apple.fileprovider.fpfs#P" "$APP" 2>/dev/null || true
    if codesign --verify --deep --strict "$APP" 2>/dev/null; then
        verified=1
        break
    fi
    sleep 0.2
done
if [ "$verified" != "1" ]; then
    echo "warning: signature verify failed in FileProvider-synced output dir (bundle itself was signed & verified in staging)" >&2
fi

echo "==> Done"
echo "App: $APP"
