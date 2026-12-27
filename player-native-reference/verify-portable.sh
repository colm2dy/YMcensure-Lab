#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -f -- "$tmp/math"; rmdir -- "$tmp"' EXIT
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror -pedantic Tests/transport_math.c -lm -o "$tmp/math"
"$tmp/math"
