#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bin="$(mktemp -t ymc-lab.XXXXXX)"
trap 'rm -f "$bin"' EXIT
xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -framework Foundation ../YMCLabState.m test_lab_state.m -o "$bin"
"$bin"
