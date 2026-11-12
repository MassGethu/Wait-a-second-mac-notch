#!/bin/zsh
# Runs the Swift Testing suite with Xcode if installed, else Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh

if [[ $TOOLCHAIN == xcode ]]; then
  # Xcode ships Swift Testing on the default search paths.
  swift test "$@"
else
  # Command Line Tools install the Testing framework but don't put it on the search path.
  DEV=$ACTIVE_DEVELOPER_DIR/Library/Developer
  F=$DEV/Frameworks
  L=$DEV/usr/lib
  swift test -Xswiftc -F -Xswiftc "$F" -Xlinker -F -Xlinker "$F" \
    -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$L" "$@"
fi
