#!/usr/bin/env bash
# Package Maya as a self-contained macOS application bundle (.app)
# Bundles both the native SwiftUI executable and the Rust core daemon.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

command -v cargo >/dev/null 2>&1 || { echo "ERROR: cargo not found in PATH" >&2; exit 1; }
command -v swift >/dev/null 2>&1 || { echo "ERROR: swift not found in PATH" >&2; exit 1; }
command -v codesign >/dev/null 2>&1 || { echo "ERROR: codesign not found in PATH" >&2; exit 1; }

# Command Line Tools SDK path resolution if needed
CLT=/Library/Developer/CommandLineTools
if [ "$(xcode-select -p 2>/dev/null)" = "$CLT" ]; then
  if [ -z "${SDKROOT:-}" ] && [ -d "$CLT/SDKs/MacOSX26.sdk" ]; then
    export SDKROOT="$CLT/SDKs/MacOSX26.sdk"
  fi
fi

echo "==> 1/4 Building maya-daemon (release)..."
(cd "$REPO_ROOT/core" && cargo build --release -p maya-daemon)
DAEMON_SRC="$REPO_ROOT/core/target/release/maya-daemon"
if [ ! -f "$DAEMON_SRC" ]; then
  echo "ERROR: Compiled daemon binary not found at $DAEMON_SRC" >&2
  exit 1
fi

echo "==> 2/4 Building Maya SwiftUI app (release)..."
(cd "$REPO_ROOT/apps/macos" && swift build -c release)
SWIFT_BIN_DIR="$(cd "$REPO_ROOT/apps/macos" && swift build -c release --show-bin-path)"
MAYA_SRC="$SWIFT_BIN_DIR/Maya"
if [ ! -f "$MAYA_SRC" ]; then
  echo "ERROR: Compiled Maya executable not found at $MAYA_SRC" >&2
  exit 1
fi

echo "==> 3/4 Assembling Maya.app bundle..."
DIST_DIR="$REPO_ROOT/dist"
APP_BUNDLE="$DIST_DIR/Maya.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$MAYA_SRC" "$MACOS_DIR/Maya"
chmod +x "$MACOS_DIR/Maya"

cp "$DAEMON_SRC" "$MACOS_DIR/maya-daemon"
chmod +x "$MACOS_DIR/maya-daemon"

cp -R "$REPO_ROOT/fixtures" "$RESOURCES_DIR/fixtures"
cp -R "$REPO_ROOT/apps/macos/Sources/Maya/Car/Model" "$RESOURCES_DIR/Model"

if [ -f "$REPO_ROOT/apps/macos/Resources/AppIcon.icns" ]; then
  cp "$REPO_ROOT/apps/macos/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Maya</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.harshabalakrishnan.maya</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Maya</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.developer-tools</string>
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
EOF

echo "==> 4/4 Codesigning bundle..."
if [ -n "${DEVELOPER_ID_APPLICATION:-}" ]; then
  echo "Signing with Developer ID Application: ${DEVELOPER_ID_APPLICATION}"
  codesign --force --sign "$DEVELOPER_ID_APPLICATION" --options runtime --timestamp "$MACOS_DIR/maya-daemon"
  codesign --force --sign "$DEVELOPER_ID_APPLICATION" --options runtime --timestamp "$MACOS_DIR/Maya"
  codesign --force --sign "$DEVELOPER_ID_APPLICATION" --options runtime --timestamp "$APP_BUNDLE"
else
  echo "DEVELOPER_ID_APPLICATION not set; applying ad-hoc signature for local Apple Silicon execution..."
  codesign --force -s - "$MACOS_DIR/maya-daemon"
  codesign --force -s - "$MACOS_DIR/Maya"
  codesign --force -s - "$APP_BUNDLE"
fi

echo "==> Verifying signature..."
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

echo "==> Successfully packaged: $APP_BUNDLE"
