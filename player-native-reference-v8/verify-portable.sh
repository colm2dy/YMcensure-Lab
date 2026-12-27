#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -f -- "$tmp/math" "$tmp/layout" "$tmp/glyphs" "$tmp/chrome"; rmdir -- "$tmp"' EXIT
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror -pedantic Tests/transport_math.c -lm -o "$tmp/math"
"$tmp/math"
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror -pedantic Tests/layout_and_tone.c -lm -o "$tmp/layout"
"$tmp/layout"
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror -pedantic Tests/rounded_glyphs.c -lm -o "$tmp/glyphs"
"$tmp/glyphs"
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror -pedantic Tests/chrome_material.c -lm -o "$tmp/chrome"
"$tmp/chrome"
