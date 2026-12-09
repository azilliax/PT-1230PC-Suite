#!/bin/bash
#
# build-app.sh: builds "PT-1230PC Suite.app" from source.
#
# Usage:
#   ./build-app.sh            build into ./build/
#   ./build-app.sh --install  build, then copy the app to /Applications
#
# Needs the Swift toolchain from Xcode or the Xcode Command Line Tools
# (install with: xcode-select --install). No other dependencies.
#
# Steps: `swift build` compiles a release executable; this script then puts it in
# a minimal .app bundle (Info.plist, icon and Help.md) and ad-hoc signs it so macOS will run it.
#
set -euo pipefail
cd "$(dirname "$0")"

INSTALL=0
if [[ "${1:-}" == "--install" ]]; then INSTALL=1; fi

if ! command -v swift >/dev/null 2>&1; then
    echo "error: 'swift' not found. Install the Command Line Tools with: xcode-select --install" >&2
    exit 1
fi

echo "==> Compiling (release)…"
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

APP="build/PT-1230PC Suite.app"
echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/PT1230PCSuite" "$APP/Contents/MacOS/PT1230PCSuite"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Help window content: edit Resources/Help.md and rebuild to change it.
cp Resources/Help.md "$APP/Contents/Resources/Help.md"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>               <string>PT-1230PC Suite</string>
    <key>CFBundleDisplayName</key>        <string>PT-1230PC Suite</string>
    <key>CFBundleIdentifier</key>         <string>local.pt1230pc.suite</string>
    <key>CFBundleExecutable</key>         <string>PT1230PCSuite</string>
    <key>CFBundlePackageType</key>        <string>APPL</string>
    <key>CFBundleIconFile</key>           <string>AppIcon</string>
    <key>CFBundleShortVersionString</key> <string>0.2.0</string>
    <key>CFBundleVersion</key>            <string>1</string>
    <key>LSMinimumSystemVersion</key>     <string>13.0</string>
    <key>LSApplicationCategoryType</key>  <string>public.app-category.productivity</string>
    <key>NSHighResolutionCapable</key>    <true/>
    <key>NSPrincipalClass</key>           <string>NSApplication</string>
</dict>
</plist>
PLIST

# Make Finder/Dock pick up the (new) icon instead of a cached one
touch "$APP"

echo "==> Ad-hoc code signing"
codesign --force --sign - "$APP"

if [[ $INSTALL -eq 1 ]]; then
    echo "==> Installing to /Applications"
    rm -rf "/Applications/PT-1230PC Suite.app"
    cp -R "$APP" "/Applications/"
    echo
    echo "Installed: /Applications/PT-1230PC Suite.app"
else
    echo
    echo "Done: $(pwd)/$APP"
    echo "Open it with:  open \"$APP\"   or install it with: ./build-app.sh --install"
fi
