#!/usr/bin/env bash
# Native checks are only meaningful on macOS/Xcode. Never claim success on Linux.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -s)" == Darwin ]] || { echo "NOT COVERED: native checks require macOS with Xcode and an iPhone Simulator." >&2; exit 2; }
if [[ -z "${DEVELOPER_DIR:-}" ]]; then
  for xcode in /Applications/Xcode_26*.app; do
    [[ ! -d "$xcode/Contents/Developer" ]] || export DEVELOPER_DIR="$xcode/Contents/Developer"
  done
fi
xcodebuild -version
sdk_version="$(xcrun --sdk iphonesimulator --show-sdk-version)"
[[ "${sdk_version%%.*}" =~ ^[0-9]+$ ]] && (( ${sdk_version%%.*} >= 26 )) || { echo "NOT COVERED: Xcode iOS 26+ SDK is required." >&2; exit 2; }
bash ios-tweak/tests/test-lyrics-format.sh
bash ios-tweak/tests/test-now-lyrics.sh --native-only
bash ios-tweak/tests/test-lrclib.sh
bash ios-tweak/tests/test-sanitized-log.sh
bash ios-tweak/tests/test-local-media.sh
bash ios-tweak/tests/test-lab-rules.sh
bash ios-tweak/tests/test-lab-state.sh
bash ios-tweak/build.sh
bash glass-preview/run-panel.sh
# The separate component/host structural fixture is useful specifically when changing native glass/host controls:
if [[ "${YMC_CHECK_HOST:-0}" == 1 ]]; then
    bash glass-preview/run.sh
    bash maple-native-fixture/run.sh
fi
printf '\nPASS: selected native fixtures and compile. NOT COVERED: physical iPhone and OS-specific Go desktop integration.\n'
