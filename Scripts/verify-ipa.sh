#!/usr/bin/env bash
set -euo pipefail
ipa="$1"
unzip -tq "$ipa"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
ditto -x -k "$ipa" "$work"
app="$work/Payload/Ladno.app"
[[ "$(xcrun lipo -archs "$app/Ladno")" == arm64 ]]
xcrun vtool -show-build "$app/Ladno" | grep -Eiq 'platform[[:space:]]+IOS[[:space:]]*$'
test -f "$app/Assets.car"
test -f "$app/Frameworks/llama.framework/llama"
[[ "$(xcrun lipo -archs "$app/Frameworks/llama.framework/llama")" == arm64 ]]
test -z "$(find "$app" -name '*.gguf' -print -quit)"
test -f "$app/PrivacyInfo.xcprivacy"
test ! -f "$app/embedded.mobileprovision"
python3 - "$app/Client/models" <<'PY'
import hashlib, json, pathlib, sys
folder = pathlib.Path(sys.argv[1])
spec = json.loads((folder / "manifest.json").read_text())
assert spec["schema"] == 1 and len(spec["models"]) == 5
for name, expected in spec["models"].items():
    weights = (folder / (name + ".f32")).read_bytes()
    assert len(weights) == expected["parameters"] * 4
    assert hashlib.sha256(weights).hexdigest() == expected["sha256"]
    assert json.loads((folder / (name + ".json")).read_text())["schema"] == 1
PY
