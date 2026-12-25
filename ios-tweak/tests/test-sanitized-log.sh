#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bin="$(mktemp -t ymc-sanitized-log.XXXXXX)"
trap 'rm -f "$bin"' EXIT
xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror -framework Foundation test_sanitized_log.m -o "$bin"
"$bin"
