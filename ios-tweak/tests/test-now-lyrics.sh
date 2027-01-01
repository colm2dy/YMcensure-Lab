#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if [[ "${1:-}" != --native-only ]]; then
    "${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror test_now_lyrics_core.c -lm -o "$tmp/core"
    "$tmp/core"
fi
if [[ "${1:-}" == --core-only ]]; then exit 0; fi
# Native fixture is separate; never claim it ran on Linux.
if [[ "$(uname -s)" == Darwin ]]; then
    xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -DYMC_NOW_LYRICS_TESTING=1 \
      -framework Foundation -framework MediaPlayer -framework QuartzCore \
      ../YMCNowPlayingLyrics.m test_now_lyrics_native.m -o "$tmp/native"
    "$tmp/native"
else
    echo "SKIP native Objective-C fixture: Apple SDK unavailable"
    if [[ "${1:-}" == --native-only ]]; then exit 2; fi
fi
