#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# Clear prior backdrop artifacts before any build/runtime or test failure
# can expose them as fresh evidence in an always-uploaded summary.
mkdir -p build/screens
# Original baseline captures must also never be stale on a failed run.
rm -f build/screens/before.png build/screens/after.png
for stage in off-before on off-after; do
    rm -f "build/screens/backdrop-$stage.png" "build/screens/backdrop-$stage.json" "build/screens/backdrop-$stage-not-settled.json"
    for attempt in 1 2 3; do
        rm -f "build/screens/backdrop-$stage-attempt-$attempt-prior.png" "build/screens/backdrop-$stage-attempt-$attempt-current.png" "build/screens/backdrop-$stage-attempt-$attempt-samples.json"
    done
done
rm -f "build/screens/backdrop-pixel-report.json" "build/screens/backdrop-not-covered.json" "build/screens/backdrop-reader-self-test.json" \
    "build/screens/backdrop-preflight-failure.json" "build/screens/backdrop-capture-failure.json" \
    "build/screens/backdrop-pixel-report-rejected.json"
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
xcrun --sdk iphonesimulator clang -arch "$(uname -m)" -isysroot "$sdk" -mios-simulator-version-min=15.0 -fobjc-arc -Wall -DYMC_GLASS_TESTING=1 -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics GlassMain.m ../ios-tweak/YMCNativeGlass.m ../ios-tweak/YMCTheme.m -o "$out/YMcensureGlassPreview"
codesign --force --sign - "$out"
udid=$("$simctl" list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; vs=sorted((k for k in d if ".iOS-" in k),key=lambda k:tuple(map(int,k.split(".iOS-")[1].split("-"))),reverse=True); picks=[x for k in vs for x in d[k] if x.get("isAvailable") and "iPhone" in x["name"]]; assert picks; print(next((x for x in picks if "17 Pro" in x["name"]),picks[0])["udid"])')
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
    cat "$container/Documents/glass-test-passed"
    sleep 2
    "$simctl" io "$udid" screenshot "build/screens/$name.png"
    if [[ ! -s "build/screens/$name.png" ]]; then
        echo "Original host $name screenshot is missing or empty"
        exit 1
    fi
done

# One further SAME-process capture on iOS 26+: a synthetic ordinary host
# with the existing opt-in backdrop probe's test admission, no real app data.
# Always discard old synthetic evidence, even when the runtime gate skips
# this capture on a later invocation in the same workspace.
for stage in off-before on off-after; do
    rm -f "$container/Documents/backdrop-$stage.ready.json" "$container/Documents/backdrop-$stage.ack"
done
rm -f "$container/Documents/backdrop-complete" "$container/Documents/backdrop-preflight.ready" "$container/Documents/backdrop-start.request"
capture_supported=$("$simctl" list devices available -j | python3 -c 'import json,sys; devices=json.load(sys.stdin)["devices"]; udid=sys.argv[1]; print("yes" if any(int(k.split(".iOS-")[1].split("-")[0])>=26 and any(x["udid"]==udid for x in v) for k,v in devices.items() if ".iOS-" in k) else "no")' "$udid")
if [[ "$capture_supported" == yes ]]; then
    # Compile before arming the time-limited visual probe, not while awaiting
    # a stage marker/ack. Same binary handles settling and final assertions.
    # Optimize the full PNG CRC/decode checker without disabling check()/throws.
    xcrun swiftc -O -framework AppKit -framework ImageIO BackdropProbePixels.swift -o build/backdrop-probe-pixels
    build/backdrop-probe-pixels --self-test | tee build/screens/backdrop-reader-self-test.json
    # Preflight and actual bounded capture use the same synthetic fixture.
    # The helper never analyzes/acknowledges a late frame.
    python3 backdrop_capture.py "$simctl" "$udid" "$bundle" "$container/Documents" build/screens build/backdrop-probe-pixels
else
    printf '%s\n' '{"result":"NOT COVERED","reason":"Synthetic backdrop visual probe requires iOS 26 or newer; earlier host regression tests ran."}' > build/screens/backdrop-not-covered.json
    cat build/screens/backdrop-not-covered.json
fi
