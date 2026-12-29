#!/usr/bin/env zsh
set -euo pipefail
unsetopt BG_NICE

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IOS_DIR="$ROOT/ios"

# When running with Command Line Tools only (without full Xcode), MacOSX27.2.sdk
# expects the Xcode-bundled SwiftUIMacros plugin for @State. Automatically fall back
# to MacOSX26.5.sdk if installed and full Xcode is not selected.
DEV_DIR="$(xcode-select -p 2>/dev/null || true)"
if [[ "$DEV_DIR" == "/Library/Developer/CommandLineTools" ]] && [[ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]]; then
  export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
fi

cd "$IOS_DIR"
echo "Building GrammairePreview (macOS native preview)..."
swift build --product GrammairePreview

BIN_DIR="$(swift build --product GrammairePreview --show-bin-path)"
APP_BIN="$BIN_DIR/GrammairePreview"
LOG_FILE="/tmp/grammaire-preview.log"

# Stop any previous GrammairePreview instance before launching the new build
pkill -x GrammairePreview 2>/dev/null || true

nohup "$APP_BIN" </dev/null >"$LOG_FILE" 2>&1 &!
APP_PID=$!

echo "GrammairePreview is running in the background (PID: $APP_PID)."
echo "Close the app window (or Cmd+Q) to stop the process. Logs: $LOG_FILE"
