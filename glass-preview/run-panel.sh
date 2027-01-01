#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
for xcode in /Applications/Xcode_26*.app; do
  [[ ! -d "$xcode/Contents/Developer" ]] || export DEVELOPER_DIR="$xcode/Contents/Developer"
done
xcodebuild -version
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
out="$PWD/build/YMcensurePanelPreview.app"
mkdir -p "$out" build/panel-screens
cp panel-Info.plist "$out/Info.plist"
xcrun --sdk iphonesimulator clang -arch "$(uname -m)" -isysroot "$sdk" -mios-simulator-version-min=17.0 -fobjc-arc -Wall -DYMC_GLASS_TESTING=1 \
  -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics -framework MediaPlayer -framework ImageIO -framework AVFoundation -framework UniformTypeIdentifiers \
  PanelMain.m ../ios-tweak/YMCAuraArtwork.m ../ios-tweak/YMCAuraAudio.m ../ios-tweak/YMCAuraPanel.m ../ios-tweak/YMCNativeGlass.m ../ios-tweak/YMCNativeCover.m ../ios-tweak/YMCTheme.m -o "$out/YMcensurePanelPreview"
codesign --force --sign - "$out"
udid=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; vs=sorted((k for k in d if ".iOS-" in k and int(k.split(".iOS-")[1].split("-")[0])>=26),key=lambda k:tuple(map(int,k.split(".iOS-")[1].split("-"))),reverse=True); picks=[x for k in vs for x in d[k] if x.get("isAvailable") and "iPhone" in x["name"]]; assert picks, "An installed iOS 26+ iPhone simulator is required"; print(next((x for x in picks if "17 Pro" in x["name"]),picks[0])["udid"])')
xcrun simctl boot "$udid" || true
xcrun simctl bootstatus "$udid" -b
xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
bundle=com.ymcensure.panel.preview
xcrun simctl install "$udid" "$out"
container=$(xcrun simctl get_app_container "$udid" "$bundle" data)
# Critical local UI integration smoke: swipe/rapid transitions and large Dynamic Type.
# Both fixture modes already check import and overwrite protection.
# A screenshot is not required for a successful structural assertion.
capture(){
    local name="$1"
    shift
    xcrun simctl terminate "$udid" "$bundle" || true
    rm -f "$container/Documents/panel-test-passed" "build/panel-screens/$name.txt" "build/panel-screens/$name.png"
    xcrun simctl launch "$udid" "$bundle" "$@"
    for i in {1..25}; do [[ -s "$container/Documents/panel-test-passed" ]] && break; sleep 1; done
    if [[ ! -s "$container/Documents/panel-test-passed" ]]; then
        xcrun simctl spawn "$udid" log show --last 2m --style compact --predicate 'process == "YMcensurePanelPreview"' | tail -100 || true
        echo "Settings-panel assertions did not complete ($name)"
        return 1
    fi
    grep -q '^PASS actual settings sheet ' "$container/Documents/panel-test-passed"
    cp "$container/Documents/panel-test-passed" "build/panel-screens/$name.txt"
    cat "build/panel-screens/$name.txt"; echo
    if [[ "${YMC_CAPTURE_SCREENSHOTS:-0}" == 1 ]]; then
        sleep 1
        xcrun simctl io "$udid" screenshot "build/panel-screens/$name.png"
        [[ -s "build/panel-screens/$name.png" ]]
    fi
}
capture transition --transition
capture accessibility --large
xcrun simctl spawn "$udid" log show --last 5m --style compact --predicate 'process == "YMcensurePanelPreview"' > build/panel-screens/runtime.log || true
