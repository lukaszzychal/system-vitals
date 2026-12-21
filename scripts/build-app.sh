#!/usr/bin/env bash
# Builds "System Vitals.app" (menu bar only, no Dock icon) and, with --install, copies it to ~/Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/System Vitals.app"
VERSION="$(cat VERSION)"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
swift build -c release --product SystemVitals
swift build -c release --product SystemVitalsWidget
swift build -c release --product SystemVitalsBrowserHost
BIN_DIR="$(swift build -c release --show-bin-path)"
BINARY="$BIN_DIR/SystemVitals"
WIDGET="$APP/Contents/PlugIns/SystemVitalsWidget.appex"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINARY" "$APP/Contents/MacOS/SystemVitals"
# Browser extension support: the native messaging host and the unpacked extension to load in the browser.
cp "$BIN_DIR/SystemVitalsBrowserHost" "$APP/Contents/MacOS/SystemVitalsBrowserHost"
cp -R browser-extension "$APP/Contents/Resources/browser-extension"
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

# Desktop widget: a WidgetKit extension inside the app.
mkdir -p "$WIDGET/Contents/MacOS"
cp "$BIN_DIR/SystemVitalsWidget" "$WIDGET/Contents/MacOS/SystemVitalsWidget"
cat > "$WIDGET/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>SystemVitalsWidget</string>
  <key>CFBundleDisplayName</key><string>System Vitals</string>
  <key>CFBundleIdentifier</key><string>dev.lukaszzychal.system-vitals.widget</string>
  <key>CFBundleExecutable</key><string>SystemVitalsWidget</string>
  <key>CFBundlePackageType</key><string>XPC!</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>CFBundleDevelopmentRegion</key><string>pl</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSExtension</key>
  <dict><key>NSExtensionPointIdentifier</key><string>com.apple.widgetkit-extension</string></dict>
</dict>
</plist>
PLIST

# Ad-hoc signature: enough for local use. The widget first, with its sandbox entitlements; --deep on
# the app would sign it again without them.
codesign --force --sign - --entitlements scripts/widget.entitlements "$WIDGET"
codesign --force --sign - "$APP/Contents/MacOS/SystemVitalsBrowserHost"
codesign --force --sign - "$APP"
# Keep the build copy out of LaunchServices: two registered copies with different build numbers make
# macOS refuse every widget reload ("Bundle version did not match").
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$LSREGISTER" -u "$PWD/$APP" 2>/dev/null || true
echo "Built: $APP"

if [[ "${1:-}" == "--install" ]]; then
  mkdir -p "$HOME/Applications"
  pkill -x SystemVitals 2>/dev/null || true
  rm -rf "$HOME/Applications/System Vitals.app"
  cp -R "$APP" "$HOME/Applications/"
  "$LSREGISTER" -f "$HOME/Applications/System Vitals.app"
  # A widget process of the old version keeps running and macOS rejects its reloads; it restarts on demand.
  pkill -f "Applications/System Vitals.app/Contents/PlugIns/SystemVitalsWidget.appex/" 2>/dev/null || true
  open "$HOME/Applications/System Vitals.app"
  echo "Installed and started: ~/Applications/System Vitals.app"
fi
