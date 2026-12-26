#!/bin/bash
# Local pack. This build reuses /Applications/Godot.app instead of embedding an editor.
set -euo pipefail
cd "$(dirname "$0")/.."
engine=/Applications/Godot.app/Contents/MacOS/Godot
app="build/local/荒野驾驶.app/Contents"
mkdir -p "$app"/{MacOS,Resources}
touch build/.gdignore
"$engine" --headless --log-file "$PWD/build/import.log" --import
"$engine" --headless --log-file "$PWD/build/pack.log" --export-pack "Sable macOS" "$PWD/$app/Resources/Sable.pck"
"$engine" --headless --log-file "$PWD/build/icon.log" --script tools/icon.gd
iconutil -c icns build/Sable.iconset -o "$app/Resources/Sable.icns"
clang -Os -Wall tools/launcher.c -o "$app/MacOS/Sable"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDisplayName</key><string>荒野驾驶</string>
<key>CFBundleName</key><string>Wilderness Driving</string>
<key>CFBundleIdentifier</key><string>game.wilderness.sable.local</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>0.16.0</string>
<key>CFBundleExecutable</key><string>Sable</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>Sable</string>
<key>NSHighResolutionCapable</key><false/>
</dict></plist>
PLIST
codesign --force --sign - "$app/.."
codesign --verify --strict "$app/.."
