#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
for xcode in /Applications/Xcode_26*.app; do
  [[ ! -d "$xcode/Contents/Developer" ]] || export DEVELOPER_DIR="$xcode/Contents/Developer"
done
xcodebuild -version
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
out="$PWD/build/YMcensureGlassPreview.app"
mkdir -p "$out" build/screens
cp Info.plist "$out/Info.plist"
xcrun --sdk iphonesimulator clang -arch "$(uname -m)" -isysroot "$sdk" -mios-simulator-version-min=15.0 -fobjc-arc -Wall -DYMC_GLASS_TESTING=1 -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics GlassMain.m ../ios-tweak/YMCNativeGlass.m ../ios-tweak/YMCTheme.m -o "$out/YMcensureGlassPreview"
codesign --force --sign - "$out"
udid=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; vs=sorted((k for k in d if ".iOS-" in k),key=lambda k:tuple(map(int,k.split(".iOS-")[1].split("-"))),reverse=True); picks=[x for k in vs for x in d[k] if x.get("isAvailable") and "iPhone" in x["name"]]; assert picks; print(next((x for x in picks if "17 Pro" in x["name"]),picks[0])["udid"])')
xcrun simctl boot "$udid" || true
xcrun simctl bootstatus "$udid" -b
xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
bundle=com.ymcensure.glass.preview
xcrun simctl install "$udid" "$out"
container=$(xcrun simctl get_app_container "$udid" "$bundle" data)
for name in before after; do
    xcrun simctl terminate "$udid" "$bundle" || true
    rm -f "$container/Documents/glass-test-passed"
    xcrun simctl launch "$udid" "$bundle" "--$name"
    for i in {1..20}; do [[ -f "$container/Documents/glass-test-passed" ]] && break; sleep 1; done
    if [[ ! -f "$container/Documents/glass-test-passed" ]]; then
        xcrun simctl spawn "$udid" log show --last 2m --style compact --predicate 'process == "YMcensureGlassPreview"' | tail -100 || true
        echo "Glass preview assertions did not complete"
        exit 1
    fi
    cat "$container/Documents/glass-test-passed"
    sleep 2
    xcrun simctl io "$udid" screenshot "build/screens/$name.png"
done
