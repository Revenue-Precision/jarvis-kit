#!/usr/bin/env bash
# tests/scrub.sh — run before every commit: no secrets, no personal data outside the places that are meant to have it.
#   gitleaks (if installed) on the working tree, then grep checks:
#   HARD  (fail anywhere, profiles included): key-shaped strings, any /home/<user>/ path, the RP e-mail domain, phone numbers,
#         .env / key files
#   SOFT  (fail outside the allowlist): names, company, ids, e-mail addresses. Allowlisted hits are printed as "intentional".
#   --hard  only the hard checks decide the result (jarvis-contribute uses it: nothing secret may leave a computer;
#           names are for the maintainers' review).
# Exit 0 = clean.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2
ROOT=$PWD
fail=0
files() { git ls-files --cached --others --exclude-standard 2>/dev/null || find . -type f -not -path './.git/*' | sed 's|^\./||'; }

if command -v gitleaks >/dev/null; then
  echo "== gitleaks"
  gitleaks detect --no-git --source "$ROOT" --redact -v || fail=1
else
  echo "== gitleaks not installed: grep checks only"
fi

echo "== forbidden files"
bad=$(files | grep -E '(^|/)\.env($|\.)|\.pem$|\.key$|id_rsa|id_ed25519|credentials|/\.claude/|(^|/)voice/archive|style-profile\.md|tasks\.json$|session-id$|\.jsonl$' || true)
if [ -n "$bad" ]; then echo "$bad"; fail=1; else echo "   none"; fi

# shellcheck disable=SC2016
HARD=(
  'key: sk_'        '(^|[^A-Za-z0-9])sk_(live|test|proj|ant)?[_-]?[A-Za-z0-9]{12,}'
  'key: re_'        '(^|[^A-Za-z0-9_])re_[A-Za-z0-9]{16,}'
  'key: AIza'       'AIza[0-9A-Za-z_-]{20,}'
  'key: JWT'        'eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}'
  'key: ghp_'       'gh[pousr]_[A-Za-z0-9]{20,}'
  'key: slack'      'xox[abposr]-[A-Za-z0-9-]{10,}'
  'key: generic'    '(api[_-]?key|secret|token|password)["'"'"' ]*[:=] *["'"'"'][A-Za-z0-9/+_-]{16,}'
  'home path'       '/home/[a-z_][a-z0-9_-]*/'
  'RP e-mail'       '@revenueprecision\.com'
  'phone'           '(\+[0-9]{2,3}[ .-]?)[0-9]{2,4}[ .-]?[0-9]{3}[ .-]?[0-9]{3,4}([^0-9]|$)'
)
echo "== hard checks (anywhere)"
for ((i = 0; i < ${#HARD[@]}; i += 2)); do
  hits=$(files | tr '\n' '\0' | xargs -0 grep -nIE -- "${HARD[i+1]}" 2>/dev/null || true)   # (-0, not GNU's -d: macOS's xargs has no -d, and the checks then found nothing)
  if [ -n "$hits" ]; then echo "   FAIL ${HARD[i]}:"; echo "$hits" | sed 's/^/      /' | cut -c1-200; fail=1; fi
done
[ $fail = 0 ] && echo "   clean"

# Soft checks: personal names, company, ids, addresses. The allowlist says where they are intentional.
# (names of Alex and the people in his setup, his company, Supabase-style project refs, Chrome app ids, Discord-style ids, e-mails)
SOFT='\bAlex\b|\bgrafto\b|Grafto|\bLowk\b|\bFil\b|Thomas\b|Revenue[- ]Precision|revenue-precision|call-emily\.com|\b[a-z]{20}\b|\b[a-p]{32}\b|\b[0-9]{17,20}\b|[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z.]{2,}'
allowed() {   # path → 0 if personal data is intentional there
  case $1 in
    profiles/alex/*) return 0 ;;                                   # the profile-alex preset
    profiles/server/*) return 0 ;;                                 # the RP team-server preset (company repos, no secrets)
    README.md|CHANGELOG.md|docs/*) return 0 ;;                     # say where it came from / what's RP-specific
    site/*) return 0 ;;                                            # the public landing page names its publisher and repo
    modules/desktop/apps/*/LICENSE) return 0 ;;                    # copyright line of Alex's own apps
    CONTRIBUTING.md|SECURITY.md|.github/*) return 0 ;;             # the project's own pages name its repository and maintainers
    LICENSE) return 0 ;;                                           # the kit's own copyright line
    tests/scrub.sh) return 0 ;;                                    # the names it looks for
  esac; return 1
}
echo "== soft checks (names, company, ids, addresses)"
soft_fail=0; intentional=0
while IFS= read -r f; do
  hits=$(grep -nIE -- "$SOFT" "$f" 2>/dev/null | grep -vE 'noreply@anthropic\.com|user@host|you@example\.com|@(example|anthropic)\.com|Revenue Precision–specific|applicationframehost' || true)
  [ -n "$hits" ] || continue
  if allowed "$f"; then intentional=$((intentional + $(wc -l <<<"$hits")))
  else echo "   FAIL $f:"; echo "$hits" | sed 's/^/      /' | cut -c1-200; soft_fail=1; fi
done < <(files)
[ $soft_fail = 0 ] && echo "   clean outside the allowlist ($intentional intentional line(s) in profiles/alex, docs and app licences)"
[ $soft_fail = 1 ] && [ "${1:-}" != --hard ] && fail=1

echo "== intentional personal data, by file"
while IFS= read -r f; do
  allowed "$f" || continue
  n=$(grep -cIE -- "$SOFT" "$f" 2>/dev/null || true)
  [ "${n:-0}" -gt 0 ] && printf '   %-58s %s line(s)\n' "$f" "$n"
done < <(files)

echo; [ $fail = 0 ] && echo "SCRUB: PASS" || echo "SCRUB: FAIL"
exit $fail
