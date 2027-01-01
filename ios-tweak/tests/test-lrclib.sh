#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ "$(uname -s)" == Darwin ]] || { echo "NOT COVERED: LRCLIB Foundation fixture requires macOS" >&2; exit 2; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -DYMC_LRCLIB_TESTING=1 -framework Foundation \
    ../YMCLRCLIBProvider.m test-lrclib-native.m -o "$tmp/lrclib"
"$tmp/lrclib"
