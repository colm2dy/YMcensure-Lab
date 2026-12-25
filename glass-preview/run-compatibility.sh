#!/bin/bash
# Diagnostic only: vary the fixture's compatibility plist key, not production.
set -euo pipefail
cd "$(dirname "$0")"
for xcode in /Applications/Xcode_26*.app; do
  [[ ! -d "$xcode/Contents/Developer" ]] || export DEVELOPER_DIR="$xcode/Contents/Developer"
done
xcodebuild -version
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
build="$PWD/build/compatibility-probe"
out="$build/YMcensurePanelPreview.app"
unsigned="$build/unsigned-panel"
mkdir -p "$out"
# Compile and validate the analyzer before spending simulator time.
xcrun swiftc -framework AppKit ProbePixels.swift -o "$build/probe-pixels"
"$build/probe-pixels" --self-test | tee "$build/analyzer-self-test.txt"
# One compilation only; each variant gets the identical unsigned executable.
xcrun --sdk iphonesimulator clang -arch "$(uname -m)" -isysroot "$sdk" -mios-simulator-version-min=17.0 -fobjc-arc -Wall -DYMC_GLASS_TESTING=1 \
  -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics -framework AVFoundation -framework UniformTypeIdentifiers \
  PanelMain.m ../ios-tweak/YMCNativeGlass.m ../ios-tweak/YMCTheme.m -o "$unsigned"
shasum -a 256 "$unsigned" | tee "$build/unsigned-binary-sha256.txt"
udid=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; vs=sorted((k for k in d if ".iOS-26-" in k),key=lambda k:tuple(map(int,k.split(".iOS-")[1].split("-"))),reverse=True); picks=[x for k in vs for x in d[k] if x.get("isAvailable") and "iPhone" in x["name"]]; assert picks, "No installed iOS26 iPhone simulator"; print(next((x for x in picks if x["name"]=="iPhone 17 Pro"),picks[0])["udid"])')
echo "Same iOS26 device for both variants: $udid"
xcrun simctl list devices available | tee "$build/device-list.txt"
xcrun simctl boot "$udid" || true
xcrun simctl bootstatus "$udid" -b
xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
bundle=com.ymcensure.panel.preview
capture(){
    local flag="$1" style="$2" surface="$3" backdrop="$4"
    local name="compat-$flag-$style-$surface-$backdrop"
    local args=(--glass-probe)
    [[ "$style" != light ]] || args+=(--light)
    [[ "$surface" != capsule ]] || args+=(--probe-capsule)
    [[ "$backdrop" != green ]] || args+=(--probe-green)
    xcrun simctl terminate "$udid" "$bundle" || true
    rm -f "$container/Documents/glass-probe.json"
    xcrun simctl launch "$udid" "$bundle" "${args[@]}"
    for i in {1..20}; do [[ -f "$container/Documents/glass-probe.json" ]] && break; sleep 1; done
    if [[ ! -f "$container/Documents/glass-probe.json" ]]; then
        xcrun simctl spawn "$udid" log show --last 2m --style compact --predicate 'process == "YMcensurePanelPreview"' | tail -100 || true
        echo "Glass probe did not complete: $name"
        exit 1
    fi
    cp "$container/Documents/glass-probe.json" "$build/$name.json"
    sleep 1
    xcrun simctl io "$udid" screenshot "$build/$name.png"
}
for flag in false true; do
    # Uninstall fixture only so the system re-reads the plist and starts
    # from identical defaults. No production IPA is installed or edited.
    xcrun simctl terminate "$udid" "$bundle" || true
    xcrun simctl uninstall "$udid" "$bundle" || true
    cp panel-Info.plist "$out/Info.plist"
    /usr/libexec/PlistBuddy -c "Add :UIDesignRequiresCompatibility bool $flag" "$out/Info.plist"
    cp "$out/Info.plist" "$build/Info-$flag.plist"
    # Check that stripping the one experimental key restores the exact plist content.
    python3 -c 'import plistlib,sys; original=plistlib.load(open(sys.argv[1],"rb")); variant=plistlib.load(open(sys.argv[2],"rb")); actual=variant.pop("UIDesignRequiresCompatibility"); assert actual is (sys.argv[3]=="true"); assert original==variant' panel-Info.plist "$out/Info.plist" "$flag"
    cp "$unsigned" "$out/YMcensurePanelPreview"
    cmp "$unsigned" "$out/YMcensurePanelPreview"
    codesign --force --sign - "$out"
    xcrun simctl install "$udid" "$out"
    container=$(xcrun simctl get_app_container "$udid" "$bundle" data)
    for style in dark light; do
        for surface in sheet capsule; do
            for backdrop in magenta green; do
                capture "$flag" "$style" "$surface" "$backdrop"
            done
        done
    done
done
"$build/probe-pixels" "$build" > "$build/pixel-report.json"
cat "$build/pixel-report.json"
