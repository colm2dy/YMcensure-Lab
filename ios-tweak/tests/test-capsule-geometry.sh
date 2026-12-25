#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
BIN=$(mktemp)
trap 'rm -f "$BIN"' EXIT
cc -std=c11 -Wall -Wextra -Werror test_capsule_geometry.c -lm -o "$BIN"
"$BIN"
