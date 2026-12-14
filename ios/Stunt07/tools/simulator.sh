#!/bin/bash
set -euo pipefail
device=$(xcrun simctl list devices available -j | python3 -c 'import json,sys
phones=[d for group,ds in json.load(sys.stdin)["devices"].items() if "iOS" in group for d in ds if d["name"].startswith("iPhone")]
phones.sort(key=lambda d:d["name"]!="iPhone 15 Pro")
print(phones[0]["udid"] if phones else "")')
if [[ -z "$device" ]]; then echo "No iPhone runtime installed"; exit 1; fi
xcrun simctl bootstatus "$device" -b
xcodebuild -quiet -scheme Stunt07 -configuration Release -destination "id=$device" -sdk iphonesimulator -derivedDataPath SimDerived CODE_SIGNING_ALLOWED=NO
xcrun simctl install "$device" SimDerived/Build/Products/Release-iphonesimulator/Stunt07.app
xcrun simctl launch "$device" com.sallo22.stunt07.city
sleep 15
xcrun simctl io "$device" screenshot garage.png
xcrun simctl shutdown "$device"
