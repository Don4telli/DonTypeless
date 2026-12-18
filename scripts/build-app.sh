#!/bin/sh
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
CONFIGURATION=${1:-debug}
CACHE_ROOT="${TMPDIR:-/private/tmp}/dontypeless-build-cache"
mkdir -p "$CACHE_ROOT/clang" "$CACHE_ROOT/swift"
export CLANG_MODULE_CACHE_PATH="$CACHE_ROOT/clang"
export SWIFTPM_MODULECACHE_OVERRIDE="$CACHE_ROOT/swift"
# From the macOS 27 SDK on, SwiftUI's @State is a macro whose plugin
# (SwiftUIMacros) ships only with full Xcode, not with the Command Line Tools.
# Without Xcode, build against the macOS 26 SDK. Override with SDKROOT=...
CLT_SDK26="/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk"
if [ -z "${SDKROOT:-}" ] && [ "$(xcode-select -p 2>/dev/null)" = "/Library/Developer/CommandLineTools" ] && [ -d "$CLT_SDK26" ]; then
    export SDKROOT="$CLT_SDK26"
fi
swift build --disable-sandbox --package-path "$ROOT_DIR" -c "$CONFIGURATION"
BIN_PATH=$(swift build --disable-sandbox --package-path "$ROOT_DIR" -c "$CONFIGURATION" --show-bin-path)
APP_PATH="$ROOT_DIR/.build/DonTypeless.app"
CONTENTS="$APP_PATH/Contents"

rm -rf "$APP_PATH"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$BIN_PATH/DonTypeless" "$CONTENTS/MacOS/DonTypeless"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$CONTENTS/Resources/AppIcon.icns"
cp "$ROOT_DIR/Resources/whisper_sidecar.py" "$CONTENTS/Resources/whisper_sidecar.py"
# Accessibility (TCC) permission is bound to the code signature. An ad-hoc
# signature changes its cdhash on every build, so macOS silently revokes the
# grant even though the toggle still looks enabled. Signing with a persistent
# certificate anchors the grant to the identity + bundle id instead, so it
# survives rebuilds. Override with CODESIGN_IDENTITY=... ; falls back to ad-hoc.
IDENTITY=${CODESIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | awk '/^ *1\)/ {print $2; exit}')}
# Fallback: the self-signed local certificate. It is untrusted, so `-v` skips
# it, but it signs fine and its leaf hash is what TCC pins the grant to.
if [ -z "${IDENTITY:-}" ]; then
    IDENTITY=$(security find-identity -p codesigning 2>/dev/null | awk '/"DonTypeless Local Signing"/ {print $2; exit}')
fi
if [ -n "${IDENTITY:-}" ]; then
    codesign --force --sign "$IDENTITY" --identifier com.donflow.dontypeless \
        --entitlements "$ROOT_DIR/Resources/DonTypeless.entitlements" "$APP_PATH"
else
    printf '%s\n' "warning: no codesigning identity found; using ad-hoc. Accessibility permission will be revoked on every rebuild." >&2
    codesign --force --sign - --identifier com.donflow.dontypeless \
        --entitlements "$ROOT_DIR/Resources/DonTypeless.entitlements" "$APP_PATH"
fi
# TCC records are keyed to a stable, user-visible location. A bundle inside the
# hidden .build directory is neither indexed by Spotlight nor selectable in the
# Privacy & Security file picker, so install a copy into ~/Applications.
INSTALL_DIR="$HOME/Applications"
INSTALLED_APP="$INSTALL_DIR/DonTypeless.app"
mkdir -p "$INSTALL_DIR"
if [ -d "$INSTALLED_APP" ]; then
    rm -rf "$INSTALLED_APP"
fi
cp -R "$APP_PATH" "$INSTALLED_APP"
printf '%s\n' "$INSTALLED_APP"
