#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
if [[ "$(uname -s)" != Darwin ]] || ! command -v xcodebuild >/dev/null; then
    echo 'SALLO.ipa requires macOS, Xcode, and the iPhoneOS SDK.' >&2
    exit 1
fi
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
xcodebuild -project SALLO.xcodeproj -scheme SALLO -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath "$work/build" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO ONLY_ACTIVE_ARCH=NO \
    PRODUCT_BUNDLE_IDENTIFIER="${SALLO_BUNDLE_ID:-app.sallo.local}" build
mkdir -p "$work/Payload" "$root/dist"
ditto "$work/build/Build/Products/Release-iphoneos/SALLO.app" "$work/Payload/SALLO.app"
test -f "$work/Payload/SALLO.app/Client/models/manifest.json"
(cd "$work" && /usr/bin/zip -qr SALLO.ipa Payload)
mv "$work/SALLO.ipa" "$root/dist/SALLO.ipa"
printf 'IPA: %s\n' "$root/dist/SALLO.ipa"
