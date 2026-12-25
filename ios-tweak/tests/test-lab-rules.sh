#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bin="$(mktemp -t ymc-lab-rules.XXXXXX)"
trap 'rm -f "$bin"' EXIT
"${CC:-cc}" -std=c99 -Wall -Wextra -Werror test_lab_rules.c -lm -o "$bin"
"$bin"
