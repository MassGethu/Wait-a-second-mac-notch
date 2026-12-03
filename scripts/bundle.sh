#!/bin/zsh
# Builds the release binary and wraps it in a minimal, ad-hoc signed .app (works with Xcode or Command Line Tools).
# Output: build/WaitaSecondIsland.app
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh

CONFIG=${1:-release}
swift build -c "$CONFIG"
BINDIR=$(swift build -c "$CONFIG" --show-bin-path)

APP=build/WaitaSecondIsland.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINDIR/WaitaSecondIsland" "$APP/Contents/MacOS/WaitaSecondIsland"
cp "$BINDIR/island-host" "$APP/Contents/MacOS/island-host"
cp "$BINDIR/island-keep-awake" "$APP/Contents/MacOS/island-keep-awake"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Set ISLAND_SIGN_IDENTITY to a signing identity from your Keychain to retain a
# certificate-backed identity between builds. Local builds default to ad hoc.
if [[ -z "${ISLAND_SIGN_IDENTITY:-}" ]]; then
  ISLAND_SIGN_IDENTITY=$(git config --local --get island.signingIdentity || true)
fi
SIGN_IDENTITY=${ISLAND_SIGN_IDENTITY:--}
codesign --force --sign "$SIGN_IDENTITY" "$APP/Contents/MacOS/island-host"
codesign --force --sign "$SIGN_IDENTITY" "$APP/Contents/MacOS/island-keep-awake"
codesign --force --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --verbose=1 "$APP"
echo "Built $APP"
