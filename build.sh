#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
app="${1:-$root/build/DeadLine.app}"
min_macos="$(/usr/bin/plutil -extract LSMinimumSystemVersion raw -o - "$root/Info.plist")"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
xcrun swiftc -target "$(uname -m)-apple-macosx${min_macos}" -O -parse-as-library -swift-version 5 "$root"/Sources/*.swift -o "$app/Contents/MacOS/DeadLine"
cp "$root/Info.plist" "$app/Contents/Info.plist"
cp "$root/Resources/DeadLine.icns" "$root/Resources/conferences.json" "$app/Contents/Resources/"
codesign --force --sign - "$app"
"$app/Contents/MacOS/DeadLine" --self-test
