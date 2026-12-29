#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
universal=0
app=""
for arg in "$@"; do
  if [[ "$arg" == "--universal" ]]; then
    universal=1
  elif [[ -z "$app" ]]; then
    app="$arg"
  fi
done
app="${app:-$root/build/DeadLine.app}"
min_macos="$(/usr/bin/plutil -extract LSMinimumSystemVersion raw -o - "$root/Info.plist")"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
if [[ "$universal" -eq 1 ]]; then
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' EXIT
  xcrun swiftc -target "arm64-apple-macosx${min_macos}" -O -parse-as-library -swift-version 5 "$root"/Sources/*.swift -o "$tmp_dir/DeadLine-arm64"
  xcrun swiftc -target "x86_64-apple-macosx${min_macos}" -O -parse-as-library -swift-version 5 "$root"/Sources/*.swift -o "$tmp_dir/DeadLine-x86_64"
  lipo -create "$tmp_dir/DeadLine-arm64" "$tmp_dir/DeadLine-x86_64" -output "$app/Contents/MacOS/DeadLine"
else
  xcrun swiftc -target "$(uname -m)-apple-macosx${min_macos}" -O -parse-as-library -swift-version 5 "$root"/Sources/*.swift -o "$app/Contents/MacOS/DeadLine"
fi
cp "$root/Info.plist" "$app/Contents/Info.plist"
cp "$root/Resources/DeadLine.icns" "$app/Contents/Resources/"
# Older build directories may still contain the retired sample catalog.
rm -f "$app/Contents/Resources/conferences.json"
mkdir -p "$app/Contents/Resources/QuotaIcons"
for name in ChatGPT Antigravity Claude; do
  cp "$root/Resources/QuotaIcons/$name.png" "$app/Contents/Resources/QuotaIcons/"
done
mkdir -p "$app/Contents/Resources/SubmissionReaders"
cp "$root"/Resources/SubmissionReaders/*.js "$app/Contents/Resources/SubmissionReaders/"
mkdir -p "$app/Contents/Resources/licenses"
cp "$root/LICENSE" "$app/Contents/Resources/"
cp "$root"/licenses/*.txt "$app/Contents/Resources/licenses/"
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/DeadLine" --self-test
