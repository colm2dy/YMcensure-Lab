#!/usr/bin/env bash
# Required portable checks before pushing the primary branch. No external service calls.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -s)" == Linux ]] || { echo "NOT COVERED: this portable gate is tested on Linux; avoid running storage fixtures on macOS user HOME." >&2; exit 2; }
export GOTOOLCHAIN=local GOPROXY=off
GO_BIN="${GO_BIN:-go}"
go_version="$("$GO_BIN" version)"
[[ "$go_version" == "go version go"* ]] || { echo "Go 1.25+ compiler is required (set GO_BIN to its executable)." >&2; exit 2; }
# Override global/persisted Go test filters without discarding local toolchain settings.
GOFLAGS=-count=1 "$GO_BIN" test -v -count=1 ./internal/store
python3 -B -m unittest discover -s packaging/ios -v
bash ios-tweak/tests/test-capsule-geometry.sh
bin="$(mktemp)"
trap 'rm -f "$bin"' EXIT
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror ios-tweak/tests/test-import-state.c -o "$bin"
"$bin"
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror ios-tweak/tests/test_sheet_flick.c -lm -o "$bin"
"$bin"
bash ios-tweak/tests/test-now-lyrics.sh --core-only
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror ios-tweak/tests/test-native-cover.c -lm -o "$bin"
"$bin"
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror -pthread ios-tweak/tests/test-native-lyrics-request.c -o "$bin"
"$bin"
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror ios-tweak/tests/test_lyrics_guard.c -o "$bin"
"$bin"
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror ios-tweak/tests/test_player_glass_refresh.c -lm -o "$bin"
"$bin"
python3 -B ios-tweak/tests/check_player_glass_refresh.py
printf '\nPASS: portable storage, synthetic IPA packaging, state/geometry and timed lyrics guards.\n'
printf 'NOT COVERED: iOS compilation / Simulator and OS-specific desktop integration.\n'
