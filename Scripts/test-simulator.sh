#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
mkdir -p dist/simulator
runtime="$(xcrun simctl list runtimes --json | python3 -c 'import json,sys; print(next((r["identifier"] for r in reversed(json.load(sys.stdin)["runtimes"]) if r["isAvailable"] and ".iOS-" in r["identifier"]), ""))')"
if [[ -z "$runtime" ]]; then
    echo 'No iOS Simulator runtime is installed on this runner.' | tee dist/simulator/status.txt
    exit 0
fi
device="$(xcrun simctl list devices available --json | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"].get(sys.argv[1], [])
print(next((d["udid"] for d in devices if d["name"].startswith("iPhone")), ""))
' "$runtime")"
created=false
if [[ -z "$device" ]]; then
    device="$(xcrun simctl create Ladno-Smoke "iPhone 17 Pro" "$runtime")"
    created=true
fi
printf 'Simulator runtime: %s, device: %s\n' "$runtime" "$device" | tee dist/simulator/device.txt
work="$(mktemp -d)"
fixture_pid=
cleanup() {
    if [[ -n "$fixture_pid" ]]; then kill "$fixture_pid" 2>/dev/null || true; fi
    xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
    if [[ "$created" == true ]]; then xcrun simctl delete "$device" >/dev/null 2>&1 || true; fi
    rm -rf "$work"
}
trap cleanup EXIT
python3 Scripts/wiki-fixture.py >dist/simulator/server.log 2>&1 &
fixture_pid=$!
python3 - "$device" <<'PY_BOOT' | tee dist/simulator/boot.log
import subprocess, sys
try:
    subprocess.run(["xcrun", "simctl", "bootstatus", sys.argv[1], "-b"], check=True, timeout=135)
except subprocess.TimeoutExpired:
    print("CoreSimulator did not finish booting within 135 seconds.", file=sys.stderr)
    raise SystemExit(1)
PY_BOOT
echo 'Building simulator application'
xcodebuild -project Ladno.xcodeproj -scheme Ladno -configuration Debug \
    -destination "id=$device" -derivedDataPath "$work/build" CODE_SIGNING_ALLOWED=NO build \
    >dist/simulator/xcodebuild.log 2>&1 || { tail -n 100 dist/simulator/xcodebuild.log >&2; exit 1; }
app="$work/build/Build/Products/Debug-iphonesimulator/Ladno.app"
bundle="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")"
xcrun simctl uninstall "$device" "$bundle" >/dev/null 2>&1 || true
echo 'Installing simulator application'
xcrun simctl install "$device" "$app"
xcrun simctl status_bar "$device" override --time '9:41' --dataNetwork wifi --wifiMode active \
    --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState unplugged --batteryLevel 100 || true
xcrun simctl launch "$device" "$bundle" -core-smoke
container="$(xcrun simctl get_app_container "$device" "$bundle" data)/Documents"
marker="$container/core-capture.txt"
report="$container/core-smoke.json"
wait_marker() {
    local marker_name="$1"
    for i in $(seq 1 200); do
        if [[ -f "$marker" ]] && [[ "$(cat "$marker")" == "$marker_name" ]]; then return; fi
        if [[ -f "$report" ]] && grep -q '"passed":false' "$report"; then cat "$report" >&2; return 1; fi
        sleep .2
    done
    echo "Simulator did not report $marker_name" >&2
    xcrun simctl io "$device" screenshot dist/simulator/diagnostic.png || true
    if [[ -f "$report" ]]; then cp "$report" dist/simulator/smoke.json; fi
    return 1
}
wait_marker projects
xcrun simctl io "$device" screenshot dist/simulator/projects.png
wait_marker working
xcrun simctl io "$device" screenshot dist/simulator/working.png
xcrun swift Scripts/verify-simulator-screens.swift dist/simulator/projects.png dist/simulator/working.png
for i in $(seq 1 120); do
    if [[ -f "$report" ]]; then break; fi
    sleep .25
done
cp "$report" dist/simulator/smoke.json
python3 - <<'PY'
from pathlib import Path
import json
f = Path("dist/simulator/smoke.json")
report = json.loads(f.read_text())
assert report["passed"], report
f.with_name("scene-2.srt").write_text(report["file"]["body"], encoding="utf-8")
PY
xcrun simctl terminate "$device" "$bundle"
rm -f "$marker"
xcrun simctl launch "$device" "$bundle" -core-smoke
wait_marker restored
xcrun simctl terminate "$device" "$bundle"
xcrun simctl launch "$device" "$bundle"
sleep 3
xcrun simctl io "$device" screenshot dist/simulator/ladno-home.png
echo "iOS Simulator passed: clean install, models, text, project rule, SRT, JS page and restored project." | tee dist/simulator/status.txt

echo "Downloading Qwen3-1.7B for native simulator inference"
model_url="$(sed -n 's/.*static let url = URL(string: "\([^"]*\)").*/\1/p' App/LocalQwen.swift)"
test -n "$model_url"
support="$(dirname "$container")/Library/Application Support/AssistantModels"
mkdir -p "$support"
curl -fLsS --retry 2 --max-time 420 "$model_url" -o "$support/Qwen3-1.7B-Q4_K_M.gguf"

qwen_output="$container/qwen-smoke.json"
run_qwen() {
    local expected="$1"
    shift
    xcrun simctl terminate "$device" "$bundle"
    rm -f "$qwen_output"
    xcrun simctl launch "$device" "$bundle" -qwen-smoke "$@"
    for i in $(seq 1 360); do
        if [[ -f "$qwen_output" ]]; then
            cp "$qwen_output" "dist/simulator/qwen-$expected.json"
            python3 - "$qwen_output" "$expected" <<'PY_QWEN'
import json, sys
with open(sys.argv[1]) as f:
    result = json.load(f)
assert result.get("passed"), result
assert result.get("restored") == (sys.argv[2] == "restored"), result
print(result)
PY_QWEN
            return
        fi
        sleep .5
    done
    echo "Qwen did not return a smoke-test result ($expected)." >&2
    xcrun simctl io "$device" screenshot "dist/simulator/qwen-$expected.png" || true
    return 1
}
run_qwen first
run_qwen restored -qwen-restored
echo "Qwen3-1.7B passed both Russian turns using the native runtime and restored the model and search after relaunch."     | tee dist/simulator/qwen-status.txt
