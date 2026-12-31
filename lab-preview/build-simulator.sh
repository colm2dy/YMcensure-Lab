#!/bin/bash
# Builds a standalone test application (no IPA base, no account, no network).
set -euo pipefail
cd "$(dirname "$0")"
if [[ -z "${DEVELOPER_DIR:-}" ]]; then
 for xcode in /Applications/Xcode_26*.app; do
  [[ ! -d "$xcode/Contents/Developer" ]] || export DEVELOPER_DIR="$xcode/Contents/Developer"
 done
fi
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
out="${1:-$PWD/build/YMcensureLabPreview.app}"
mkdir -p "$out"
cp Info.plist "$out/Info.plist"
xcrun --sdk iphonesimulator clang -arch "$(uname -m)" -isysroot "$sdk" -mios-simulator-version-min=15.0 -fobjc-arc -Wall \
  -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics -framework ImageIO \
  -framework AVFoundation -framework UniformTypeIdentifiers -framework MediaPlayer \
  PreviewMain.m ../ios-tweak/YMCAuraArtwork.m ../ios-tweak/YMCAuraAudio.m ../ios-tweak/YMCAuraPanel.m ../ios-tweak/YMCLocalPlayerVC.m ../ios-tweak/YMCLocalMedia.m ../ios-tweak/YMCLabState.m ../ios-tweak/YMCTheme.m \
  -o "$out/YMcensureLabPreview"
codesign --force --sign - "$out"
file "$out/YMcensureLabPreview"
printf 'Preview: %s\n' "$out"
