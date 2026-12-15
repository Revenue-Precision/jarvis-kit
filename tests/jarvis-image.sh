#!/usr/bin/env bash
# tests/jarvis-image.sh — smoke checks for jarvis-image (no real API calls).
set -euo pipefail

KIT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$KIT/modules/core/home/.local/bin/jarvis-image"

pass=0
fail=0
check() {
  if eval "$2" >/dev/null 2>&1; then
    pass=$((pass + 1))
    echo "  PASS $1"
  else
    fail=$((fail + 1))
    echo "  FAIL $1"
  fi
}

echo "jarvis-image checks"
check "jarvis-image exists and is executable" "[ -x '$SCRIPT' ]"
check "node jarvis-image --help exits 0" "node '$SCRIPT' --help"
check "jarvis-image contains no API key-looking string (AIza)" "! grep -q 'AIza' '$SCRIPT'"

echo
echo "RESULT: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
