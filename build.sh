#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/cache dist
stage="$(mktemp -d "${TMPDIR:-/tmp}/Porosha.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
name="Пороша.app"
app="$stage/$name"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns LICENSE "$app/Contents/Resources/"
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macos14.0" -module-cache-path build/cache \
    -O -whole-module-optimization Sources/Snowhush/*.swift -o "$app/Contents/MacOS/Porosha"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
(cd "$stage" && /usr/bin/zip -Xqr Porosha-Mac.zip "$name")
cp "$stage/Porosha-Mac.zip" dist/
ditto --norsrc "$app" "dist/$name"
echo "Готово — $PWD/dist/$name"
