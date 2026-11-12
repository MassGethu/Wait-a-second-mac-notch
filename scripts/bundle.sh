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
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Ad-hoc signature ("-"): enough to run locally; not notarised.
codesign --force --sign - "$APP/Contents/MacOS/island-host"
codesign --force --sign - "$APP"
codesign --verify --verbose=1 "$APP"
echo "Built $APP"
