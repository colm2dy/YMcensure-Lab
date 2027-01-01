#!/bin/bash
# Сборка твика (нужен macOS с Xcode). Файл должен называться YMcensure.dylib: именно его
# слабая ссылка (@executable_path/YMcensure.dylib) прописана в базовой IPA (см. base/README.md).
set -euo pipefail
cd "$(dirname "$0")"
if [[ -z "${DEVELOPER_DIR:-}" ]]; then
  for xcode in /Applications/Xcode_26*.app; do
    if [[ -d "$xcode/Contents/Developer" ]]; then export DEVELOPER_DIR="$xcode/Contents/Developer"; fi
  done
fi
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
# Tests are separate: scripts/check-local.sh, scripts/check-native.sh on macOS.
BUILD_SHA=$(git rev-parse --short=8 HEAD 2>/dev/null || echo unknown)
BUILD_DATE=$(date -u +%Y-%m-%dT%H:%MZ)
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
clang -arch arm64 -isysroot "$SDK" -miphoneos-version-min=15.0 -fobjc-arc -O2 -Wall \
  -DYMC_BUILD_SHA="\"$BUILD_SHA\"" -DYMC_BUILD_DATE="\"$BUILD_DATE\"" \
  -dynamiclib -framework Foundation -framework JavaScriptCore -framework Security -framework UIKit -framework AVFoundation -framework CoreGraphics -framework QuartzCore -framework MediaPlayer -framework UniformTypeIdentifiers -framework ImageIO \
  -install_name @executable_path/YMcensure.dylib \
  -o YMcensure.dylib Tweak.m YMCUI.m YMCAuraArtwork.m YMCAuraAudio.m YMCAuraPanel.m YMCHistory.m YMCHistoryVC.m YMCRevive.m YMCTheme.m YMCExtras.m YMCNowPlayingLyrics.m YMCPlayerSubtitle.m YMCLRCLIBProvider.m YMCNativeGlass.m YMCNativeCover.m fishhook.c
file YMcensure.dylib; ls -l YMcensure.dylib
