#!/usr/bin/env bash
# tests/marketing-hub.sh — the marketing hub kit (templates/marketing-hub): its unit tests (no install: Node runs the
# TypeScript itself), the scaffold on a throwaway repo, and the drift check on that copy.
#   MH_NODE_MODULES=<an app's node_modules>  also runs the Edit tests (they need sharp).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2
KIT=templates/marketing-hub
fail=0
echo "== marketing hub kit: unit tests"
tests=("$KIT"/files/lib/marketing/tests/studio.test.ts "$KIT"/files/lib/marketing/tests/content.test.ts)
if [ -n "${MH_NODE_MODULES:-}" ] && [ -d "$MH_NODE_MODULES/sharp" ]; then tests+=("$KIT"/files/lib/marketing/tests/edit.test.ts); export MH_NODE_MODULES; else echo "   (Edit tests skipped: set MH_NODE_MODULES to an app's node_modules with sharp)"; fi
(cd "$KIT" && node --no-warnings --import ./test-register.mjs --test "${tests[@]#"$KIT"/}") > /tmp/mh-tests.log 2>&1 || fail=1
grep -E '^(# |ℹ )(tests|pass|fail) ' /tmp/mh-tests.log | sed 's/^/   /'
[ $fail = 0 ] || { grep -B2 -A12 'not ok' /tmp/mh-tests.log | head -80; }

echo "== marketing hub kit: scaffold + drift check on a throwaway repo"
tmp=$(mktemp -d)
( cd "$tmp" && git init -q && git commit -q --allow-empty -m init && mkdir -p app/admin supabase/migrations && echo '{"name":"x"}' > package.json )
if bash scripts/add-marketing-hub "$tmp" --schema demo --ai-table ai_calls --ai-at created_at --migrations supabase/migrations --product Demo --no-branch > /tmp/mh-scaffold.log 2>&1 \
  && [ -f "$tmp/lib/marketing/studio.ts" ] && [ -f "$tmp/marketing.config.ts" ] && [ -f "$tmp/docs/marketing/directories.md" ] \
  && ls "$tmp"/supabase/migrations/*marketing?hub*.sql >/dev/null 2>&1 && ! grep -q '<s>\|<ai_log>' "$tmp"/supabase/migrations/*marketing?hub*.sql \
  && bash scripts/check-marketing-hub "$tmp" > /tmp/mh-check.log 2>&1; then
  echo "   PASS scaffold copies the kit, fills the migration, and the drift check passes on the copy"
else
  echo "   FAIL scaffold or drift check"; tail -20 /tmp/mh-scaffold.log /tmp/mh-check.log 2>/dev/null; fail=1
fi
echo "// changed" >> "$tmp/lib/marketing/growth.ts"
if bash scripts/check-marketing-hub "$tmp" > /tmp/mh-check2.log 2>&1; then echo "   FAIL drift check missed a changed file"; fail=1; else echo "   PASS drift check names a changed file"; fi
rm -rf "$tmp"
[ $fail = 0 ] && echo "marketing hub kit: PASS" || echo "marketing hub kit: FAIL"
exit $fail
