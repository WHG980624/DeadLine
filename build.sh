#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
app="${1:-$root/build/DeadLine.app}"
export MACOSX_DEPLOYMENT_TARGET=15.0
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
xcrun swiftc -O -parse-as-library -swift-version 5 "$root"/Sources/*.swift -o "$app/Contents/MacOS/DeadLine"
cp "$root/Info.plist" "$app/Contents/Info.plist"
cp "$root/Resources/DeadLine.icns" "$root/Resources/conferences.json" "$app/Contents/Resources/"
codesign --force --sign - "$app"
"$app/Contents/MacOS/DeadLine" --self-test
