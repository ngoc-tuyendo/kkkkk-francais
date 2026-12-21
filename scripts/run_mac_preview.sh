#!/usr/bin/env zsh
set -euo pipefail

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
echo "Building and launching GrammairePreview (macOS native preview)..."
swift run GrammairePreview
