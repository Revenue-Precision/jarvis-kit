#!/usr/bin/env bash
# tests/ci.sh — what runs on every pull request (.github/workflows/checks.yml). Each check compares the pull request
# with the branch it goes into, so a pull request is only held to what it changes: a failure that was already there
# doesn't block it, a new one does.
#   tests/ci.sh syntax            every bash and Python script in the kit parses
#   tests/ci.sh scrub BASE_DIR    no new personal data or secrets (tests/scrub.sh), against a checkout of the base branch
#   tests/ci.sh tests BASE_DIR    no check of tests/run.sh fails that passes on the base branch
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2
HERE=$PWD
case "${1:-}" in
syntax)
  bad=0
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    case "$(head -c 64 "$f" | tr -d '\0' | head -1)" in
      '#!'*bash*|'#!'*/sh*) bash -n "$f" 2>&1 || bad=1 ;;
      '#!'*python*) python3 -c 'import ast, sys; ast.parse(open(sys.argv[1], encoding="utf-8").read(), sys.argv[1])' "$f" 2>&1 | tail -3; [ "${PIPESTATUS[0]}" = 0 ] || bad=1 ;;
    esac
  done < <(git ls-files)
  [ $bad = 0 ] && echo "syntax: every script parses" || echo "syntax: FAIL (above)"
  exit $bad ;;
scrub)
  base=${2:?the base branch checkout}
  # one rule set for both sides: this pull request's scrub.sh
  flagged() { (cd "$1" && bash tests/scrub.sh 2>&1) | awk '/^   FAIL /{f=$2; next} /^      /{l=$0; sub(/^      [0-9]+:/, "", l); if (f != "") print f " " l; next} {f=""}' | sort -u; }
  mkdir -p "$base/tests" && cp "$HERE/tests/scrub.sh" "$base/tests/scrub.sh"
  flagged "$base" > /tmp/scrub-base.txt; flagged "$HERE" > /tmp/scrub-head.txt
  new=$(comm -13 /tmp/scrub-base.txt /tmp/scrub-head.txt)
  if [ -n "$new" ]; then echo "scrub: this pull request adds personal data or a secret:"; echo "$new" | cut -c1-220 | sed 's/^/  /'; exit 1; fi
  echo "scrub: nothing new ($(wc -l < /tmp/scrub-head.txt | tr -d ' ') line(s) already flagged on the base branch)" ;;
tests)
  base=${2:?the base branch checkout}
  failing() { (cd "$1" && bash tests/run.sh 2>&1) | tee "$2" | sed -n 's/^ *FAIL //p' | sort -u; }
  failing "$base" /tmp/tests-base.log > /tmp/tests-base.txt
  failing "$HERE" /tmp/tests-head.log > /tmp/tests-head.txt
  grep -E '^RESULT|passed' /tmp/tests-head.log | tail -3
  [ -s /tmp/tests-head.log ] && grep -q 'PASS' /tmp/tests-head.log || { echo "tests: the suite didn't run"; tail -20 /tmp/tests-head.log; exit 1; }
  new=$(comm -13 /tmp/tests-base.txt /tmp/tests-head.txt)
  if [ -n "$new" ]; then echo "tests: checks that pass on the base branch and fail here:"; echo "$new" | cut -c1-220 | sed 's/^/  /'; exit 1; fi
  echo "tests: no new failure ($(wc -l < /tmp/tests-head.txt | tr -d ' ') already failing on the base branch)" ;;
*) echo "usage: tests/ci.sh syntax | scrub BASE_DIR | tests BASE_DIR" >&2; exit 2 ;;
esac
