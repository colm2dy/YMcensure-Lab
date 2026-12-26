#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# Clear prior backdrop artifacts before any build/runtime or test failure
# can expose them as fresh evidence in an always-uploaded summary.
mkdir -p build/screens
for stage in off-before on off-after; do
    rm -f "build/screens/backdrop-$stage.png" "build/screens/backdrop-$stage.json"
done
rm -f "build/screens/backdrop-pixel-report.json" "build/screens/backdrop-not-covered.json"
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

# One further SAME-process capture on iOS 26+: a synthetic ordinary host
# with the existing opt-in backdrop probe's test admission, no real app data.
# Always discard old synthetic evidence, even when the runtime gate skips
# this capture on a later invocation in the same workspace.
for stage in off-before on off-after; do
    rm -f "$container/Documents/backdrop-$stage.ready.json" "$container/Documents/backdrop-$stage.ack"
done
rm -f "$container/Documents/backdrop-complete"
capture_supported=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; devices=json.load(sys.stdin)["devices"]; udid=sys.argv[1]; print("yes" if any(int(k.split(".iOS-")[1].split("-")[0])>=26 and any(x["udid"]==udid for x in v) for k,v in devices.items() if ".iOS-" in k) else "no")' "$udid")
if [[ "$capture_supported" == yes ]]; then
    xcrun simctl terminate "$udid" "$bundle" || true
    xcrun simctl launch "$udid" "$bundle" "--backdrop-capture"
    for stage in off-before on off-after; do
        marker="$container/Documents/backdrop-$stage.ready.json"
        for i in {1..50}; do [[ -s "$marker" ]] && break; sleep .2; done
        if [[ ! -s "$marker" ]]; then
            xcrun simctl spawn "$udid" log show --last 2m --style compact --predicate 'process == "YMcensureGlassPreview"' | tail -100 || true
            echo "Backdrop capture did not reach stage $stage"
            exit 1
        fi
        cp "$marker" "build/screens/backdrop-$stage.json"
        # Capture actual Simulator window composition, not a UIView render.
        xcrun simctl io "$udid" screenshot "build/screens/backdrop-$stage.png"
        touch "$container/Documents/backdrop-$stage.ack"
    done
    for i in {1..50}; do [[ -s "$container/Documents/backdrop-complete" ]] && break; sleep .2; done
    if [[ ! -s "$container/Documents/backdrop-complete" ]]; then
        xcrun simctl spawn "$udid" log show --last 2m --style compact --predicate 'process == "YMcensureGlassPreview"' | tail -100 || true
        echo "Backdrop capture post-capture assertions did not complete"
        exit 1
    fi
    cat "$container/Documents/backdrop-complete"
    xcrun swiftc -framework AppKit BackdropProbePixels.swift -o build/backdrop-probe-pixels
    build/backdrop-probe-pixels build/screens > build/screens/backdrop-pixel-report.json
    cat build/screens/backdrop-pixel-report.json
else
    printf '%s\n' '{"result":"NOT COVERED","reason":"Synthetic backdrop visual probe requires iOS 26 or newer; earlier host regression tests ran."}' > build/screens/backdrop-not-covered.json
    cat build/screens/backdrop-not-covered.json
fi
