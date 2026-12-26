#!/bin/bash
# Reproducible universal macOS release. Uses a project-local export template.
set -euo pipefail
cd "$(dirname "$0")/.."
engine="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
mkdir -p build/standalone
touch build/.gdignore
if [ ! -f build/macos.zip ]; then
    local_template="$HOME/Library/Application Support/Godot/export_templates/4.8.stable/macos.zip"
    if [ -f "$local_template" ]; then
        cp "$local_template" build/macos.zip
    else
        echo "请把 Godot 4.8 官方导出模板中的 templates/macos.zip 放到 build/，或运行 tools/build_local.sh 创建本机启动器。" >&2
        exit 2
    fi
fi
"$engine" --headless --log-file "$PWD/build/import.log" --import
"$engine" --headless --log-file "$PWD/build/release.log" --export-release "Sable macOS" "$PWD/build/WildernessDriving.zip"
if grep -E '(SCRIPT ERROR|ERROR:|Failed to export)' build/import.log build/release.log; then
    exit 1
fi
zip -q -j build/WildernessDriving.zip docs/Godot-Licenses.txt docs/开始驾驶.txt
# Stage a complete bundle, confirm both architectures and its signature, then
# move it into place. A currently running game keeps its open file handles.
staging="$(mktemp -d "$PWD/build/standalone/run-XXXXXXXX")"
ditto -x -k build/WildernessDriving.zip "$staging"
new="$staging/Wilderness Driving.app"
codesign --verify --strict "$new"
lipo "$new/Contents/MacOS/Wilderness Driving" -verify_arch arm64 x86_64
if [ -d build/荒野驾驶.app ]; then
    mv build/荒野驾驶.app "$staging/previous.app"
fi
mv "$new" build/荒野驾驶.app
echo "已导出 build/荒野驾驶.app 和 build/WildernessDriving.zip"
