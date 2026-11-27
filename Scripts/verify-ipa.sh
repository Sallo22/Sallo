#!/usr/bin/env bash
set -euo pipefail

ipa="$1"
unzip -tq "$ipa"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
ditto -x -k "$ipa" "$work"
app="$work/Payload/SALLO.app"
llama="$app/Frameworks/llama.framework/llama"
for file in "$app/SALLO" "$llama"; do
    [[ "$(xcrun lipo -archs "$file")" == arm64 ]]
    xcrun vtool -show-build "$file" | grep -Eiq 'platform[[:space:]]+IOS[[:space:]]*$'
done
test -f "$app/Assets.car"
test -f "$app/PrivacyInfo.xcprivacy"
test ! -f "$app/embedded.mobileprovision"
otool -L "$app/SALLO" | grep -F '@rpath/llama.framework/llama'
