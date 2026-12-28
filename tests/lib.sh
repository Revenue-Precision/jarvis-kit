# shellcheck shell=bash
# tests/lib.sh — sourced by the test suites that run under `set -o pipefail`.
#
# `some-command | grep -q text` can fail there although the text is in the output: grep stops reading at the first match,
# the command still has lines to write, its pipe is closed, and pipefail reports the command's broken pipe as the result
# of the check. Whether it happens depends on how busy the computer is, so a different check failed on each run of the
# same code (and `! some-command | grep -q text` could pass although the text was there).
# This `grep -q` gives the same answer after reading everything. A command that really fails still fails its check.
grep() {
  [[ ${1:-} =~ ^-[A-Za-z]*q[A-Za-z]*$ ]] || { command grep "$@"; return; }
  local n rc opts=${1/q/}; shift
  [ "$opts" = - ] || set -- "$opts" "$@"
  n=$(command grep "$@" | wc -c; exit "${PIPESTATUS[0]}"); rc=$?
  [ "$((n))" -gt 0 ] && return 0   # as with -q: a match is a match, even when another file couldn't be read
  return $rc
}
