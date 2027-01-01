#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
for xcode in /Applications/Xcode_26*.app; do [[ ! -d "$xcode/Contents/Developer" ]]||export DEVELOPER_DIR="$xcode/Contents/Developer";done
xcodebuild -version
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
out="$PWD/build/MapleTest.app"; mkdir -p "$out"
cp Info.plist "$out/Info.plist"
xcrun --sdk iphonesimulator clang -arch "$(uname -m)" -isysroot "$sdk" -mios-simulator-version-min=26.0 -fobjc-arc -Wall -DYMC_GLASS_TESTING=1 -DYMC_NOW_LYRICS_TESTING=1 -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics -framework MediaPlayer -framework ImageIO -framework UniformTypeIdentifiers Main.m ../ios-tweak/YMCNowPlayingLyrics.m ../ios-tweak/YMCPlayerSubtitle.m ../ios-tweak/YMCAuraArtwork.m ../ios-tweak/YMCNativeGlass.m ../ios-tweak/YMCNativeCover.m ../ios-tweak/YMCTheme.m -o "$out/MapleTest"
codesign --force --sign - "$out"
udid=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; vs=sorted((k for k in d if ".iOS-" in k and int(k.split(".iOS-")[1].split("-")[0])>=26),key=lambda k:tuple(map(int,k.split(".iOS-")[1].split("-"))),reverse=True); picks=[x for k in vs for x in d[k] if x.get("isAvailable") and "iPhone" in x["name"] and "Pro" in x["name"]]; assert picks,"iOS 26+ Pro simulator required"; print(picks[0]["udid"])')
xcrun simctl boot "$udid" || true
xcrun simctl bootstatus "$udid" -b
bundle=com.ymcensure.maple.fixture
xcrun simctl install "$udid" "$out"
container=$(xcrun simctl get_app_container "$udid" "$bundle" data)
rm -f "$container/Documents/maple-fixture-result"
xcrun simctl launch "$udid" "$bundle"
for i in {1..45}; do [[ -s "$container/Documents/maple-fixture-result" ]] && break; sleep 1; done
if [[ ! -s "$container/Documents/maple-fixture-result" ]];then xcrun simctl spawn "$udid" log show --last 2m --style compact --predicate 'process == "MapleTest"' | tail -100; exit 1;fi
cp "$container/Documents/maple-fixture-result" build/result.txt
cat build/result.txt; echo
grep -q '^PASS real UIKit fixture' build/result.txt
grep -Fq 'synced subtitle through player lifecycle' build/result.txt
xcrun simctl io "$udid" screenshot build/fixture.png
