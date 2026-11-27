#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
if [[ "$(uname -s)" != Darwin ]] || ! command -v xcodebuild >/dev/null; then
    echo 'SALLO.ipa requires macOS with Xcode 26 and the iPhoneOS SDK.' >&2
    exit 1
fi
sdk="$(xcrun --sdk iphoneos --show-sdk-version)"
if [[ "${sdk%%.*}" -lt 26 ]]; then
    echo 'Xcode must provide the iOS 26 SDK for Liquid Glass.' >&2
    exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
tag=b12816
asset="llama-${tag}-xcframework.zip"
checksum=eb389a5f60b38b08cf0057e6008fb934910b513ec3906597cd5f04b071bf8e20
if [[ ! -f Vendor/llama.xcframework/Info.plist ]] || [[ "$(cat Vendor/llama.sha256 2>/dev/null || true)" != "$checksum" ]]; then
    mkdir -p Vendor
    curl -fLsS --retry 3 -o "$work/$asset" "https://github.com/ggml-org/llama.cpp/releases/download/$tag/$asset"
    (cd "$work" && printf '%s  %s\n' "$checksum" "$asset" | shasum -a 256 -c)
    ditto -x -k "$work/$asset" "$work/framework"
    rm -rf Vendor/llama.xcframework
    mv "$work/framework/build-apple/llama.xcframework" Vendor/
    printf '%s\n' "$checksum" > Vendor/llama.sha256
fi

xcodebuild -project SALLO.xcodeproj -scheme SALLO -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath "$work/build" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO ONLY_ACTIVE_ARCH=NO \
    PRODUCT_BUNDLE_IDENTIFIER="${SALLO_BUNDLE_ID:-app.sallo.local}" build

mkdir -p "$work/Payload" "$root/dist"
app="$work/build/Build/Products/Release-iphoneos/SALLO.app"
ditto "$app" "$work/Payload/SALLO.app"
test -f "$work/Payload/SALLO.app/Frameworks/llama.framework/llama"
(cd "$work" && /usr/bin/zip -qr SALLO.ipa Payload)
mv "$work/SALLO.ipa" "$root/dist/SALLO.ipa"
printf 'IPA: %s\n' "$root/dist/SALLO.ipa"
