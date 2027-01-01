#!/usr/bin/env zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IOS_DIR="$ROOT/ios"
APP_NAME="Grammaire Active"
EXEC_NAME="GrammairePreview"
BUNDLE_ID="com.grammaireactive.app"
APP_VERSION="0.1.0"
APP_BUILD="1"

CONFIG="release"
INSTALL_MODE=""
INSTALL_DIR="/Applications"
OPEN_AFTER=0
OUTPUT_PATH="$ROOT/build/${APP_NAME}.app"

usage() {
  cat <<'EOF'
Usage: scripts/build_mac_app.sh [options]

Packages GrammairePreview into a standalone macOS .app bundle with a persistent
AppIcon.icns icon so you can pin it to the Dock and open it by clicking without
recompiling.

Options:
  --release              Build optimized Release binary (default)
  --debug                Build faster incremental Debug binary
  --output <path>        Custom .app destination (default: build/Grammaire Active.app)
  --install              Copy the built .app into /Applications (fallback: ~/Applications)
  --install-dir <dir>    Install into a specific directory (implies --install)
  --open                 Launch the built/installed .app after packaging
  -h, --help             Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --release)
      CONFIG="release"
      shift
      ;;
    --debug)
      CONFIG="debug"
      shift
      ;;
    --output)
      OUTPUT_PATH="$2"
      shift 2
      ;;
    --install)
      INSTALL_MODE="yes"
      shift
      ;;
    --install-dir)
      INSTALL_MODE="yes"
      INSTALL_DIR="$2"
      shift 2
      ;;
    --open)
      OPEN_AFTER=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

# When running with Command Line Tools only (without full Xcode), MacOSX27.2.sdk
# expects the Xcode-bundled SwiftUIMacros plugin for @State. Automatically fall back
# to MacOSX26.5.sdk if installed and full Xcode is not selected.
DEV_DIR="$(xcode-select -p 2>/dev/null || true)"
if [[ "$DEV_DIR" == "/Library/Developer/CommandLineTools" ]] && [[ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]]; then
  export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
fi

echo "Building ${EXEC_NAME} (${CONFIG})..."
cd "$IOS_DIR"
swift build -c "$CONFIG" --product "$EXEC_NAME"

BIN_DIR="$(swift build -c "$CONFIG" --product "$EXEC_NAME" --show-bin-path)"
BIN_PATH="$BIN_DIR/$EXEC_NAME"
SPM_BUNDLE="$BIN_DIR/GrammaireCore_${EXEC_NAME}.bundle"

if [[ ! -x "$BIN_PATH" ]]; then
  echo "Error: built executable not found at $BIN_PATH" >&2
  exit 1
fi
if [[ ! -d "$SPM_BUNDLE" ]]; then
  echo "Error: SwiftPM resource bundle not found at $SPM_BUNDLE" >&2
  exit 1
fi

# Generate and cache macOS-styled rounded .icns icon from AppIcon.png
ASSETS_DIR="$IOS_DIR/GrammaireActive/App/Assets.xcassets"
ICON_SRC="$ASSETS_DIR/AppIcon.appiconset/AppIcon.png"
BRAND_SRC="$ASSETS_DIR/BrandIcon.imageset/BrandIcon.png"
BG_SRC="$ASSETS_DIR/AppBackground.imageset/AppBackground.jpg"

ICON_CACHE_DIR="$ROOT/build/.mac_icon_cache"
ICNS_PATH="$ICON_CACHE_DIR/AppIcon.icns"
mkdir -p "$ICON_CACHE_DIR"

if [[ ! -f "$ICNS_PATH" || "$ICON_SRC" -nt "$ICNS_PATH" ]]; then
  echo "Generating macOS AppIcon.icns..."
  ROUNDED_PNG="$ICON_CACHE_DIR/AppIcon_1024_rounded.png"
  ICONSET_DIR="$ICON_CACHE_DIR/AppIcon.iconset"
  rm -rf "$ICONSET_DIR"
  mkdir -p "$ICONSET_DIR"

  swift - "$ICON_SRC" "$ROUNDED_PNG" <<'SWIFT'
import AppKit
import Foundation

guard CommandLine.arguments.count == 3 else {
    fputs("Usage: render_icon <input.png> <output.png>\n", stderr)
    exit(1)
}

let inputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let outputURL = URL(fileURLWithPath: CommandLine.arguments[2])

guard let rawIcon = NSImage(contentsOf: inputURL) else {
    fputs("Failed to load icon image at \(inputURL.path)\n", stderr)
    exit(1)
}

let size = 1024
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size,
    pixelsHigh: size,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("Failed to allocate bitmap rep\n", stderr)
    exit(1)
}

rep.size = NSSize(width: size, height: size)

guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
    fputs("Failed to create graphics context\n", stderr)
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = ctx
ctx.imageInterpolation = .high

let fullRect = NSRect(x: 0, y: 0, width: size, height: size)
NSColor.clear.setFill()
fullRect.fill()

// Match Apple macOS icon grid (824x824 squircle inside 1024x1024 canvas)
let iconRect = fullRect.insetBy(dx: 100, dy: 100)
let radius: CGFloat = 185
let path = NSBezierPath(roundedRect: iconRect, xRadius: radius, yRadius: radius)

NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
shadow.shadowOffset = NSSize(width: 0, height: -14)
shadow.shadowBlurRadius = 28
shadow.set()
NSColor.white.setFill()
path.fill()
NSGraphicsContext.restoreGraphicsState()

path.addClip()
rawIcon.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1.0)

NSGraphicsContext.restoreGraphicsState()

guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG data\n", stderr)
    exit(1)
}
try pngData.write(to: outputURL, options: .atomic)
SWIFT

  for sz in 16 32 128 256 512; do
    double_sz=$((sz * 2))
    sips -z "$sz" "$sz" "$ROUNDED_PNG" --out "$ICONSET_DIR/icon_${sz}x${sz}.png" >/dev/null
    sips -z "$double_sz" "$double_sz" "$ROUNDED_PNG" --out "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" >/dev/null
  done

  iconutil -c icns "$ICONSET_DIR" -o "$ICNS_PATH"
fi

# Assemble .app bundle inside a staging directory so the bundle keeps its exact `.app` name during codesign
OUT_PARENT="$(dirname "$OUTPUT_PATH")"
OUT_BASENAME="$(basename "$OUTPUT_PATH")"
mkdir -p "$OUT_PARENT"
STAGE_DIR="$ROOT/build/.mac_app_stage.$$"
trap 'rm -rf "$STAGE_DIR"' EXIT
STAGE_APP="$STAGE_DIR/$OUT_BASENAME"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_APP/Contents/MacOS" "$STAGE_APP/Contents/Resources"

cp "$BIN_PATH" "$STAGE_APP/Contents/MacOS/$EXEC_NAME"
chmod +x "$STAGE_APP/Contents/MacOS/$EXEC_NAME"

# Copy SwiftPM resources bundle + standalone UI assets
ditto "$SPM_BUNDLE" "$STAGE_APP/Contents/Resources/GrammaireCore_${EXEC_NAME}.bundle"
cp "$ICNS_PATH" "$STAGE_APP/Contents/Resources/AppIcon.icns"
[[ -f "$BRAND_SRC" ]] && cp "$BRAND_SRC" "$STAGE_APP/Contents/Resources/BrandIcon.png"
[[ -f "$BG_SRC" ]] && cp "$BG_SRC" "$STAGE_APP/Contents/Resources/AppBackground.jpg"

printf 'APPL????' > "$STAGE_APP/Contents/PkgInfo"

cat > "$STAGE_APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>vi</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>${EXEC_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${APP_BUILD}</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.education</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
PLIST

# Ad-hoc sign so macOS LaunchServices trusts the bundle structure & icon
codesign --force --deep --sign - "$STAGE_APP"

if [[ "$OPEN_AFTER" -eq 1 || "$INSTALL_MODE" == "yes" ]]; then
  if pkill -x "$EXEC_NAME" 2>/dev/null; then
    for _ in {1..15}; do
      pgrep -x "$EXEC_NAME" >/dev/null 2>&1 || break
      sleep 0.1
    done
  fi
fi

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

if [[ "$INSTALL_MODE" == "yes" ]]; then
  if [[ "$INSTALL_DIR" == "/Applications" && ! -w "/Applications" ]]; then
    INSTALL_DIR="$HOME/Applications"
  fi
  mkdir -p "$INSTALL_DIR"
  DEST_APP="$INSTALL_DIR/${APP_NAME}.app"
  rm -rf "$DEST_APP"
  ditto "$STAGE_APP" "$DEST_APP"
  touch "$DEST_APP"
  # Remove any leftover local build copy so Spotlight/Launchpad doesn't list 2 apps
  if [[ -d "$OUTPUT_PATH" && "$OUTPUT_PATH" != "$DEST_APP" ]]; then
    [[ -x "$LSREGISTER" ]] && "$LSREGISTER" -u "$OUTPUT_PATH" >/dev/null 2>&1 || true
    rm -rf "$OUTPUT_PATH"
  fi
  if [[ -x "$LSREGISTER" ]]; then
    "$LSREGISTER" -f "$DEST_APP" >/dev/null 2>&1 || true
  fi
  TARGET_APP="$DEST_APP"
  echo "Installed standalone app to: $TARGET_APP"
else
  rm -rf "$OUTPUT_PATH"
  mv "$STAGE_APP" "$OUTPUT_PATH"
  touch "$OUTPUT_PATH"
  if [[ -x "$LSREGISTER" ]]; then
    "$LSREGISTER" -f "$OUTPUT_PATH" >/dev/null 2>&1 || true
  fi
  TARGET_APP="$OUTPUT_PATH"
  echo "Built standalone app at: $TARGET_APP"
fi

if [[ "$OPEN_AFTER" -eq 1 ]]; then
  open "$TARGET_APP"
  echo "Launched: $TARGET_APP"
fi
