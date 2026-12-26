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
compact_stages=(capsule-compact-ready capsule-compact-error capsule-compact-error-large capsule-compact-done)
clear_compact_requests(){
    local stage
    for stage in "${compact_stages[@]}"; do
        rm -f "$container/Documents/$stage.request" "$container/Documents/$stage.ready"
    done
}
capture_compact(){
    local stage i
    for stage in "${compact_stages[@]}"; do
        # The fixture has already passed its original checks. Request a
        # state, await its atomic marker, then capture actual composited UI.
        : > "$container/Documents/$stage.request"
        for i in {1..25}; do [[ -s "$container/Documents/$stage.ready" ]] && break; sleep 1; done
        if [[ ! -s "$container/Documents/$stage.ready" ]]; then
            xcrun simctl spawn "$udid" log show --last 2m --style compact --predicate 'process == "YMcensurePanelPreview"' | tail -100 || true
            echo "Compact capsule snapshot did not complete ($stage)"
            exit 1
        fi
        grep -q '^PASS compact screenshot ' "$container/Documents/$stage.ready"
        cat "$container/Documents/$stage.ready"
        echo
        cp "$container/Documents/$stage.ready" "build/panel-screens/$stage.txt"
        if [[ "$stage" != capsule-compact-done ]]; then
            sleep 1
            xcrun simctl io "$udid" screenshot "build/panel-screens/$stage.png"
        fi
    done
    clear_compact_requests
}
capture(){
    local name="$1"
    shift
    xcrun simctl terminate "$udid" "$bundle" || true
    rm -f "$container/Documents/panel-test-passed"
    if [[ "$name" == capsule ]]; then
        clear_compact_requests
        local stage
        for stage in "${compact_stages[@]}"; do
            rm -f "build/panel-screens/$stage.png" "build/panel-screens/$stage.txt"
        done
    fi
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
    # Preserve the undocked capsule.png; additional captures use the same
    # already running simulator fixture, never another launch.
    if [[ "$name" == capsule ]]; then capture_compact; fi
}
capture capsule --capsule --compact-snapshots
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
