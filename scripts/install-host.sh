#!/bin/zsh
# Registers the island's native-messaging host with Google Chrome for this user.
# Usage: ./scripts/install-host.sh <extension-id>
#   Find the ID at chrome://extensions (Developer mode) under "Wait a Second".
# Undo:  rm ~/Library/Application\ Support/Google/Chrome/NativeMessagingHosts/com.waitasecond.island.json
set -euo pipefail
cd "$(dirname "$0")/.."

ID=${1:?"usage: $0 <chrome-extension-id>"}
[[ $ID =~ '^[a-p]{32}$' ]] || { echo "That doesn't look like a Chrome extension ID (32 letters a-p)." >&2; exit 1; }

HOST="$PWD/build/WaitaSecondIsland.app/Contents/MacOS/island-host"
[[ -x $HOST ]] || { echo "Build the app first: ./scripts/bundle.sh" >&2; exit 1; }

DIR="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts"
mkdir -p "$DIR"
# Chrome requires an absolute path; only the listed extension may connect.
cat > "$DIR/com.waitasecond.island.json" <<EOF
{
  "name": "com.waitasecond.island",
  "description": "Wait a Second notch island",
  "path": "$HOST",
  "type": "stdio",
  "allowed_origins": ["chrome-extension://$ID/"]
}
EOF
echo "Installed $DIR/com.waitasecond.island.json"
echo "Now reload the extension at chrome://extensions."
