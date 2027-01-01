#!/bin/bash
# Optional local host/control integration fixture. Screenshots are opt-in.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/screens
rm -f build/screens/{before,after}.{png,txt}
for xcode in /Applications/Xcode_26*.app; do
  [[ ! -d "$xcode/Contents/Developer" ]] || export DEVELOPER_DIR="$xcode/Contents/Developer"
done
xcodebuild -version
# Resolve the selected Xcode's simulator tool once, outside capture deadlines.
simctl=$(xcrun --find simctl)
[[ -x "$simctl" ]]
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
out="$PWD/build/YMcensureGlassPreview.app"
mkdir -p "$out" build/screens
cp Info.plist "$out/Info.plist"
xcrun --sdk iphonesimulator clang -arch "$(uname -m)" -isysroot "$sdk" -mios-simulator-version-min=15.0 -fobjc-arc -Wall -DYMC_GLASS_TESTING=1 -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics -framework MediaPlayer -framework ImageIO -framework UniformTypeIdentifiers GlassMain.m ../ios-tweak/YMCAuraArtwork.m ../ios-tweak/YMCNativeGlass.m ../ios-tweak/YMCNativeCover.m ../ios-tweak/YMCTheme.m -o "$out/YMcensureGlassPreview"
codesign --force --sign - "$out"
udid=$("$simctl" list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; vs=sorted((k for k in d if ".iOS-" in k and int(k.split(".iOS-")[1].split("-")[0])>=26),key=lambda k:tuple(map(int,k.split(".iOS-")[1].split("-"))),reverse=True); picks=[x for k in vs for x in d[k] if x.get("isAvailable") and "iPhone" in x["name"]]; assert picks, "An installed iOS 26+ iPhone simulator is required"; print(next((x for x in picks if "17 Pro" in x["name"]),picks[0])["udid"])')
"$simctl" boot "$udid" || true
"$simctl" bootstatus "$udid" -b
"$simctl" status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
bundle=com.ymcensure.glass.preview
"$simctl" install "$udid" "$out"
container=$("$simctl" get_app_container "$udid" "$bundle" data)
for name in before after; do
    "$simctl" terminate "$udid" "$bundle" || true
    rm -f "$container/Documents/glass-test-passed"
    "$simctl" launch "$udid" "$bundle" "--$name"
    for i in {1..20}; do [[ -f "$container/Documents/glass-test-passed" ]] && break; sleep 1; done
    if [[ ! -f "$container/Documents/glass-test-passed" ]]; then
        "$simctl" spawn "$udid" log show --last 2m --style compact --predicate 'process == "YMcensureGlassPreview"' | tail -100 || true
        echo "Glass preview assertions did not complete"
        exit 1
    fi
    cp "$container/Documents/glass-test-passed" "build/screens/$name.txt"
    cat "build/screens/$name.txt"; echo
    if [[ "${YMC_CAPTURE_SCREENSHOTS:-0}" == 1 ]]; then
        sleep 2
        "$simctl" io "$udid" screenshot "build/screens/$name.png"
        [[ -s "build/screens/$name.png" ]]
    fi
done

