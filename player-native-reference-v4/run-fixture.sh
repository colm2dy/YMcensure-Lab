#!/usr/bin/env bash
# Synthetic fixture only. Takes an already booted simulator UDID; does not launch a CI workflow.
set -euo pipefail
cd "$(dirname "$0")"
command -v xcrun >/dev/null || { echo "Needs macOS with Xcode and iOS Simulator; no native run." >&2; exit 2; }
udid=${1:?Usage: ./run-fixture.sh BOOTED-SIMULATOR-UDID [new-output-dir]}
out=${2:-"$(mktemp -d)/result"}; mkdir -p "$out"; out=$(cd "$out" && pwd)
app="$out/PlayerFixture.app"; bundle=test.ymc.playerreference.v4
mkdir "$app" # fail closed rather than use an old executable
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun --sdk iphonesimulator clang -isysroot "$sdk" -target "$(uname -m)-apple-ios15.0-simulator" -fobjc-arc -fblocks -Wall -Wextra -Wno-unused-parameter -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics -o "$app/PlayerFixture" Fixture/main.m Sources/YMCPlayerView.m
cp Fixture/Info.plist "$app/Info.plist"
cp Fixture/cover.png "$app/cover.png"
codesign --force --sign - "$app"
xcrun simctl install "$udid" "$app"
data=$(xcrun simctl get_app_container "$udid" "$bundle" data)
# Random receipt name prevents accepting an old fixture result.
token=$(uuidgen)
run() { xcrun simctl launch --terminate-running-process "$udid" "$bundle" "$@"; }
wait_file() {
  local f=$1
  for ((i=0;i<80;i++)); do [[ -s "$f" ]] && return 0; sleep 0.25; done
  echo "Timed out waiting for fixture: $f" >&2; return 1
}
for size in normal ax; do
  run -acceptance "-$size" -receipt "$token-$size"
  r="$data/Documents/acceptance-$token-$size.txt"; wait_file "$r"; cp "$r" "$out/acceptance-$size.txt"
  printf '%s: ' "$size"; cat "$r"; echo; grep -q '^PASS native' "$r" || exit 1
done
cat "$out/acceptance-normal.txt" "$out/acceptance-ax.txt" > "$out/acceptance.txt"
if [[ "${YMC_CAPTURE_SCREENSHOTS:-0}" == 1 ]]; then
for mode in artwork lyrics coreOnly black blackLyrics unboundLyrics themeMenu; do
  run "-$mode" -ready "$token-$mode"
  if ! wait_file "$data/Documents/ready-$token-$mode.txt"; then continue; fi
  # Screenshot transport is non-gating; never wait forever or package stale evidence.
  python3 - "$udid" "$out/$mode.png" <<'PY_CAPTURE' || echo "Screenshot unavailable: $mode" >&2
import os,subprocess,sys
dest=sys.argv[2]; tmp=dest+".tmp.png"
try:
    subprocess.run(["xcrun","simctl","io",sys.argv[1],"screenshot",tmp],check=True,timeout=18)
    if os.path.getsize(tmp)<128: raise ValueError("empty screenshot")
    os.replace(tmp,dest)
finally:
    if os.path.exists(tmp): os.unlink(tmp)
PY_CAPTURE
done
fi
echo "Fixture output: $out (not a third-party host)"
