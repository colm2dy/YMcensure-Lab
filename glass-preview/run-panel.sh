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
  -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics -framework AVFoundation -framework UniformTypeIdentifiers \
  PanelMain.m ../ios-tweak/YMCNativeGlass.m ../ios-tweak/YMCTheme.m -o "$out/YMcensurePanelPreview"
codesign --force --sign - "$out"
udid=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; vs=sorted((k for k in d if ".iOS-" in k),key=lambda k:tuple(map(int,k.split(".iOS-")[1].split("-"))),reverse=True); picks=[x for k in vs for x in d[k] if x.get("isAvailable") and "iPhone" in x["name"]]; assert picks; print(next((x for x in picks if "17 Pro" in x["name"]),picks[0])["udid"])')
xcrun simctl boot "$udid" || true
xcrun simctl bootstatus "$udid" -b
xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
bundle=com.ymcensure.panel.preview
xcrun simctl install "$udid" "$out"
container=$(xcrun simctl get_app_container "$udid" "$bundle" data)
capture(){
    local name="$1"
    shift
    xcrun simctl terminate "$udid" "$bundle" || true
    rm -f "$container/Documents/panel-test-passed"
    xcrun simctl launch "$udid" "$bundle" "$@"
    for i in {1..25}; do [[ -f "$container/Documents/panel-test-passed" ]] && break; sleep 1; done
    if [[ ! -f "$container/Documents/panel-test-passed" ]]; then
        xcrun simctl spawn "$udid" log show --last 2m --style compact --predicate 'process == "YMcensurePanelPreview"' | tail -100 || true
        echo "Actual settings-panel assertions did not complete ($name)"
        exit 1
    fi
    cat "$container/Documents/panel-test-passed"
    echo
    cp "$container/Documents/panel-test-passed" "build/panel-screens/$name.txt"
    sleep 1
    xcrun simctl io "$udid" screenshot "build/panel-screens/$name.png"
}
capture capsule --capsule
capture portrait
capture transition --transition
capture rebuild --rebuild
capture sheet-light --light
capture analytics --analytics
capture status-ready --status-ready
capture status-error --status-error
capture status-empty --status-empty
capture accessibility --large
capture import --import
capture landscape --landscape --import
capture dialog --dialog
capture dialog-accessibility --dialog --large
capture dialog-landscape --dialog --landscape
capture dialog-keyboard --keyboard
capture slider-dense --transparency-dense
capture slider-fractional --transparency-fractional
capture slider-fractional-relaunch-light --transparency-restore --light
capture slider-transparent --transparency-transparent
capture slider-transparent-light --transparency-transparent --light
capture slider-dense-light --transparency-dense --light

xcrun simctl spawn "$udid" log show --last 5m --style compact --predicate 'process == "YMcensurePanelPreview"' > build/panel-screens/runtime.log || true
