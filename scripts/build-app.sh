#!/usr/bin/env bash
# Builds "System Vitals.app" (menu bar only, no Dock icon) and, with --install, copies it to ~/Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/System Vitals.app"
VERSION="$(cat VERSION)"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
BUILD_FLAGS=(-c release --product SystemVitals)
swift build "${BUILD_FLAGS[@]}"
BINARY="$(swift build "${BUILD_FLAGS[@]}" --show-bin-path)/SystemVitals"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINARY" "$APP/Contents/MacOS/SystemVitals"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>System Vitals</string>
  <key>CFBundleDisplayName</key><string>System Vitals</string>
  <key>CFBundleIdentifier</key><string>dev.lukaszzychal.system-vitals</string>
  <key>CFBundleExecutable</key><string>SystemVitals</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>CFBundleDevelopmentRegion</key><string>pl</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>© 2026 Łukasz Zychal · GPL-3.0</string>
</dict>
</plist>
PLIST

# Ad-hoc signature: enough for local use and for notification permission later.
codesign --force --deep --sign - "$APP"
echo "Built: $APP"

if [[ "${1:-}" == "--install" ]]; then
  mkdir -p "$HOME/Applications"
  pkill -x SystemVitals 2>/dev/null || true
  rm -rf "$HOME/Applications/System Vitals.app"
  cp -R "$APP" "$HOME/Applications/"
  open "$HOME/Applications/System Vitals.app"
  echo "Installed and started: ~/Applications/System Vitals.app"
fi
