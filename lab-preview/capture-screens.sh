#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
for xcode in /Applications/Xcode_26*.app; do
  [[ ! -d "$xcode/Contents/Developer" ]] || export DEVELOPER_DIR="$xcode/Contents/Developer"
done
xcodebuild -version
bash build-simulator.sh
xcrun simctl list devices available
udid=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; vs=sorted((k for k in d if ".iOS-" in k),key=lambda k:tuple(map(int,k.split(".iOS-")[1].split("-"))),reverse=True); picks=[x for k in vs for x in d[k] if x.get("isAvailable") and "iPhone" in x["name"]]; assert picks,"no available iPhone simulator"; print(next((x for x in picks if "17 Pro" in x["name"]),picks[0])["udid"])')
xcrun simctl boot "$udid" || true
xcrun simctl bootstatus "$udid" -b
xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState unplugged --batteryLevel 100
xcrun simctl install "$udid" build/YMcensureLabPreview.app
bundle=com.ymcensure.lab.preview
container=$(xcrun simctl get_app_container "$udid" "$bundle" data)
python3 seed-demo.py "$container"
mkdir -p build/screens
for name in player library queue settings collections lyrics stats; do
  xcrun simctl terminate "$udid" "$bundle" || true
  xcrun simctl launch "$udid" "$bundle" --auto-open --demo-screen "$name"
  sleep 4
  xcrun simctl io "$udid" screenshot "build/screens/$name.png"
done
