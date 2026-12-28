#!/bin/bash
# Synthetic iPhone Simulator only. Never use a device SDK or build an IPA.
set -euo pipefail
cd "$(dirname "$0")"
[[ "$(uname -s)" == Darwin ]] || { echo "NOT RUN: native test host requires macOS/Xcode 26 and iOS Simulator"; exit 2; }
if [[ -z "${DEVELOPER_DIR:-}" ]]; then
  for xcode in /Applications/Xcode_26*.app; do
    [[ ! -d "$xcode/Contents/Developer" ]] || export DEVELOPER_DIR="$xcode/Contents/Developer"
  done
fi
xcodebuild -version
sdk_version=$(xcrun --sdk iphonesimulator --show-sdk-version)
(( ${sdk_version%%.*} >= 26 )) || { echo "iOS Simulator SDK >=26 required"; exit 2; }
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
# Fresh run directory cannot contain old binaries, receipts or captures.
run_dir=${1:-"$(mktemp -d)/run"}; mkdir "$run_dir"; run_dir=$(cd "$run_dir" && pwd)
out="$run_dir/SyntheticMenuFixture.app"; mkdir "$out"
cp Fixture/Info.plist "$out/Info.plist"
xcrun --sdk iphonesimulator clang -arch "$(uname -m)" -isysroot "$sdk" -mios-simulator-version-min=17.0 -fobjc-arc -fblocks -Wall -DYMC_GLASS_TESTING=1 \
  -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics -framework AVFoundation -framework UniformTypeIdentifiers \
  Fixture/main.m ios-tweak/YMCTheme.m Player/YMCPlayerView.m -o "$out/SyntheticMenuFixture"
codesign --force --sign - "$out"
udid=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; choices=[(k,v) for k,v in d.items() if ".iOS-" in k and int(k.split(".iOS-")[1].split("-")[0])>=26]; picks=[x for k,v in sorted(choices,reverse=True) for x in v if x.get("isAvailable") and "iPhone" in x["name"]]; assert picks,"iPhone Simulator 26+ required"; print(next((x for x in picks if "17 Pro" in x["name"]),picks[0])["udid"])')
xcrun simctl boot "$udid" || true
xcrun simctl bootstatus "$udid" -b
bundle=test.ymc.syntheticmenu.v9
xcrun simctl install "$udid" "$out"
container=$(xcrun simctl get_app_container "$udid" "$bundle" data)
wait_receipt(){
    local path=$1
    for ((i=0;i<120;i++)); do [[ -s "$path" ]] && return 0; sleep .25; done
    xcrun simctl spawn "$udid" log show --last 2m --style compact --predicate 'process == "SyntheticMenuFixture"' | tail -100 || true
    echo "FAIL missing fresh receipt: $path" >&2;return 1
}
for stage in fresh restore; do
    nonce=$(uuidgen)
    receipt="$container/Documents/acceptance-$nonce.txt"
    [[ ! -e "$receipt" ]]
    xcrun simctl launch --terminate-running-process "$udid" "$bundle" "--$stage" --token "$nonce"
    wait_receipt "$receipt"
    expected=oled; [[ "$stage" != restore ]] || expected=artwork
    grep -q '^PASS synthetic test host only' "$receipt"
    grep -Fq "mode=$expected · stage=$stage token=$nonce ·" "$receipt"
    cp "$receipt" "$run_dir/$stage.txt";cat "$run_dir/$stage.txt"
done
if [[ "${YMC_CAPTURE_SCREENSHOTS:-0}" == 1 ]]; then
    for mode in artwork oledLyrics menuTop menuAppearance; do
        nonce=$(uuidgen); receipt="$container/Documents/ready-$nonce.txt"
        [[ ! -e "$receipt" ]]
        launch=$(xcrun simctl launch --terminate-running-process "$udid" "$bundle" --capture "$mode" --token "$nonce")
        printf '%s\n' "$launch"
        pid=$(printf '%s' "$launch" | awk -F ': *' '{print $NF}')
        [[ "$pid" =~ ^[0-9]+$ ]]
        wait_receipt "$receipt"
        python3 capture_verified.py capture "$udid" "$mode" "$nonce" "$pid" "$receipt" "$run_dir/$mode.png"
        cp "$receipt" "$run_dir/$mode-ready.txt"
    done
fi
printf '\nPASS isolated native test host only; no real Yandex host integration, device build or media. Output: %s\n' "$run_dir"
