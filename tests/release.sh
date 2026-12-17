# shellcheck shell=bash
# tests/release.sh — sourced by tests/run.sh (uses its ok/bad/check, $KIT, $T). Drives jarvis-release (docs/DEPLOYS.md)
# with a fake `gh`, `vercel` and `systemctl`: nothing reaches GitHub or Vercel.
HR=$T/home-release; FR=$T/fake-release; mkdir -p "$HR/.config/jarvis" "$HR/.local/bin" "$FR"
JR=$KIT/modules/work/home/.local/bin/jarvis-release
# the shipped template, rendered the way the installer does
python3 "$KIT/lib/kitlib.py" render /dev/null "$KIT/modules/work/home/.config/jarvis/release.json.tmpl" "$FR/shipped.json" 2>/dev/null
# the team's own list of projects (docs/DEPLOYS.md) is kept beside the module, out of the public copy of the kit
python3 "$KIT/lib/kitlib.py" render /dev/null "$KIT/modules/work/extras/release.team.json.tmpl" "$FR/team.json" 2>/dev/null
printf '#!/bin/sh\necho "$*" >> "%s/audit.log"\n' "$FR" > "$HR/.local/bin/jarvis-log"
printf '#!/bin/sh\necho "$*" >> "%s/notify.log"\n' "$FR" > "$HR/.local/bin/jarvis-notify"
cat > "$FR/gh" <<'FAKE'
#!/usr/bin/env bash
printf 'GH:%s\n' "$*" >> "$FAKE_REL/gh.log"
case "$*" in
"api user --jq .login") echo "${FAKE_LOGIN-owner}" ;;
"api repos/acme/shop/collaborators/"*) case ${2##*/} in sam|robin) exit 0 ;; *) exit 1 ;; esac ;;
"pr list -R acme/shop --base main"*) cat "$FAKE_REL/prs.json" ;;
"pr list -R"*) echo '[]' ;;
"pr view 7 -R acme/shop --json mergeable") echo '{"mergeable":"MERGEABLE"}' ;;
"pr view "*"--json mergeCommit") echo "{\"mergeCommit\":{\"oid\":\"merge${3}aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\"}}" ;;
"pr merge"*) [ -n "${FAKE_MERGE_FAIL:-}" ] && { echo "not mergeable" >&2; exit 1; } ;;
esac
exit 0
FAKE
cat > "$FR/vercel" <<'FAKE'
#!/usr/bin/env bash
printf 'VC:%s\n' "$*" >> "$FAKE_REL/vercel.log"
st=$(cat "$FAKE_REL/vercel-state" 2>/dev/null)
echo "Vercel CLI 99.0.0"
[ -z "$st" ] && { echo '{"deployments":[]}'; exit 0; }
echo "{\"deployments\":[{\"url\":\"shop-x1-acme.vercel.app\",\"state\":\"$st\",\"createdAt\":1}]}"
FAKE
printf '#!/bin/sh\necho "$*" >> "%s/systemctl.log"\n' "$FR" > "$FR/systemctl"
chmod +x "$FR/gh" "$FR/vercel" "$FR/systemctl" "$HR/.local/bin/jarvis-log" "$HR/.local/bin/jarvis-notify"
R() { HOME=$HR FAKE_REL=$FR PATH="$FR:$PATH" "$JR" "$@" 2>&1 || true; }
pr() {   # number author head labels(csv) draft mergeable
  local l; l=$(jq -cn --arg s "$4" '$s | split(",") | map(select(. != "") | {name: .})')
  jq -cn --argjson n "$1" --arg a "$2" --arg h "$3" --argjson l "$l" --argjson d "$5" --arg m "$6" \
    '{number:$n, title:("PR " + ($n|tostring)), url:"https://github.com/acme/shop/pull/\($n)", isDraft:$d, author:{login:$a},
      headRefName:$h, headRefOid:("head\($n)"), baseRefName:"main", labels:$l, mergeable:$m, isCrossRepository:false}'
}
{ echo '['
  pr 1 sam dev "" false MERGEABLE; echo ,                       # the release PR: merges
  pr 2 sam dev "" true MERGEABLE; echo ,                        # draft
  pr 3 sam dev "hold" false MERGEABLE; echo ,                   # held
  pr 4 sam jarvis/feature "" false MERGEABLE; echo ,            # not the dev head, no label
  pr 5 robin hotfix/login "release" false MERGEABLE; echo ,     # release label: merges
  pr 6 stranger dev "" false MERGEABLE; echo ,                  # not a collaborator
  pr 7 sam dev "" false UNKNOWN; echo ,                         # GitHub hadn't computed it yet; second ask says MERGEABLE
  pr 8 sam dev "WIP" false CONFLICTING; echo ,                  # held (case-insensitive) and conflicting
  pr 9 sam dev "" false CONFLICTING                             # conflicts
  echo ']'; } > "$FR/prs.json"
cat > "$HR/.config/jarvis/release.json" <<'EOF'
{"enabled": false, "merge_as": "", "org": "acme", "team": "acme-team", "dev_branch": "dev", "release_label": "release",
 "hold_labels": ["hold", "do-not-merge", "wip"], "watch_minutes": 45,
 "repos": [{"repo": "shop", "base": "main", "vercel": ["shop-web"]}, {"repo": "acme/other", "base": "master", "vercel": ["other"]}]}
EOF

check "jarvis-release parses and is executable" "python3 -c 'import ast,sys;ast.parse(open(sys.argv[1]).read())' '$JR' && [ -x '$JR' ]"
check "shipped config: off, valid JSON, no company's projects in it" "jq -e '.enabled == false and (.repos | length) == 0' '$FR/shipped.json' >/dev/null"
check "the team's list (modules/work/extras/release.team.json.tmpl): off, every DEPLOYS.md project, valid JSON" "jq -e '.enabled == false and (.repos | length) >= 19 and ([.repos[].vercel[]] | index(\"emily-assistant\")) and ([.repos[].vercel[]] | index(\"leite-do-campo-driver-app\"))' '$FR/team.json' >/dev/null"
out=$(R run)
check "disabled: says so and calls neither gh nor vercel" "grep -q 'is off' <<<\"\$out\" && [ ! -e '$FR/gh.log' ] && [ ! -e '$FR/vercel.log' ]"

out=$(R enable)
check "enable: records merge_as from the gh login, starts the timer" "jq -e '.enabled and .merge_as == \"owner\"' '$HR/.config/jarvis/release.json' >/dev/null && grep -q 'enable --now jarvis-release.timer' '$FR/systemctl.log' && [ -f '$HR/.config/systemd/user/jarvis-release.timer' ]"

: > "$FR/gh.log"; out=$(R run --dry-run)
check "dry run: lists what would merge, merges and comments nothing" "grep -q 'acme/shop#1 would merge' <<<\"\$out\" && ! grep -q 'GH:pr merge' '$FR/gh.log' && ! grep -q 'GH:pr comment' '$FR/gh.log' && [ ! -e '$HR/.local/state/jarvis/release-state.json' ]"

: > "$FR/gh.log"; : > "$FR/vercel-state"; out=$(R run)
merged=$(grep '^GH:pr merge' "$FR/gh.log" | awk '{print $3}' | sort -n | tr '\n' ' ')
check "merges exactly the eligible PRs (#1 dev, #5 release label, #7 after re-asking)" "[ '$merged' = '1 5 7 ' ]" || echo "      merged: $merged"
check "always --merge with --match-head-commit; never squash, rebase, delete-branch or push" "[ \$(grep -c '^GH:pr merge [0-9]* -R acme/shop --merge --match-head-commit head[0-9]*\$' '$FR/gh.log') = 3 ] && ! grep -qE 'squash|rebase|delete-branch|push' '$FR/gh.log'"
log=$HR/.local/state/jarvis/release.log
check "skips drafts, held (hold / WIP), non-dev heads, non-collaborators, conflicts, and logs why" "grep -q 'shop#2 waits: draft' '$log' && grep -q 'shop#3 waits: labelled hold' '$log' && grep -q 'shop#8 waits: labelled wip' '$log' && grep -q 'shop#4 waits: head jarvis/feature is not dev' '$log' && grep -q 'shop#6 waits: author stranger is not a collaborator' '$log' && grep -q 'shop#9 waits: GitHub says CONFLICTING' '$log'"
check "every merge is in the audit log and notified" "[ \$(grep -c '^release-merge ' '$FR/audit.log') = 3 ] && grep -q 'Merged shop #1' '$FR/notify.log'"
check "watches the Vercel deploy of the merge commit with the team scope" "grep -q 'VC:ls shop-web --meta githubCommitSha=merge1a* --json --limit 5 --scope acme-team' '$FR/vercel.log' && jq -e '.watch | length == 3' '$HR/.local/state/jarvis/release-state.json' >/dev/null"

n=$(wc -l < "$log"); : > "$FR/gh.log"
echo READY > "$FR/vercel-state"; out=$(R run)
check "a skip reason is logged once, not every tick" "! sed -n '$((n+1)),\$p' '$log' | grep -q waits"
check "Ready: reported and no longer watched, no PR comment" "grep -q 'shop#1 shop-web: Ready' '$log' && jq -e '.watch == []' '$HR/.local/state/jarvis/release-state.json' >/dev/null && ! grep -q 'GH:pr comment' '$FR/gh.log'"

jq '.watch = [{"repo":"acme/shop","pr":1,"title":"PR 1","sha":"mergeB","merged":0,"projects":["shop-web"]}]' \
  "$HR/.local/state/jarvis/release-state.json" > "$FR/st" && cp "$FR/st" "$HR/.local/state/jarvis/release-state.json"
echo '[]' > "$FR/prs.json"; echo BLOCKED > "$FR/vercel-state"; : > "$FR/gh.log"; : > "$FR/notify.log"; out=$(R run)
check "Blocked: notification, PR comment, audit; never a revert" "grep -q 'shop#1 shop-web: Blocked' '$log' && grep -q 'level error.*Blocked' '$FR/notify.log' && grep -q 'GH:pr comment 1 -R acme/shop --body .*Blocked' '$FR/gh.log' && grep -q '^release-deploy-failed' '$FR/audit.log' && ! grep -qE '^GH:(pr revert|pr close|repo|api -X)' '$FR/gh.log'"
jq '.watch = [{"repo":"acme/shop","pr":5,"title":"PR 5","sha":"mergeE","merged":9999999999,"projects":["shop-web"]}]' \
  "$HR/.local/state/jarvis/release-state.json" > "$FR/st" && cp "$FR/st" "$HR/.local/state/jarvis/release-state.json"
echo ERROR > "$FR/vercel-state"; : > "$FR/gh.log"; out=$(R run)
check "Error: notification + PR comment" "grep -q 'shop#5 shop-web: Error' '$log' && grep -q 'GH:pr comment 5 -R acme/shop --body .*Error' '$FR/gh.log'"
jq '.retry_failed_deploys = true' "$HR/.config/jarvis/release.json" > "$FR/c" && cp "$FR/c" "$HR/.config/jarvis/release.json"
jq '.watch = [{"repo":"acme/shop","pr":6,"title":"PR 6","sha":"mergeF","merged":9999999999,"projects":["shop-web"]}]' \
  "$HR/.local/state/jarvis/release-state.json" > "$FR/st" && cp "$FR/st" "$HR/.local/state/jarvis/release-state.json"
: > "$FR/gh.log"; : > "$FR/vercel.log"; out=$(R run)
check "retry_failed_deploys: an Error is rebuilt once, no PR comment yet, still watched" "grep -q 'VC:redeploy shop-x1-acme.vercel.app --no-wait --scope acme-team' '$FR/vercel.log' && grep -q 'shop#6 shop-web: Error (shop-x1-acme.vercel.app), rebuilding once' '$log' && ! grep -q 'GH:pr comment 6' '$FR/gh.log' && jq -e '.watch[0].retried == [\"shop-web\"]' '$HR/.local/state/jarvis/release-state.json' >/dev/null"
: > "$FR/vercel.log"; out=$(R run)
check "retry_failed_deploys: a second Error is reported, no second rebuild" "grep -q 'GH:pr comment 6 -R acme/shop --body .*Error' '$FR/gh.log' && ! grep -q 'VC:redeploy' '$FR/vercel.log'"
jq '.retry_failed_deploys = false' "$HR/.config/jarvis/release.json" > "$FR/c" && cp "$FR/c" "$HR/.config/jarvis/release.json"

pr 11 sam dev "" false MERGEABLE | jq -s . > "$FR/prs.json"; : > "$FR/gh.log"
out=$(HOME=$HR FAKE_REL=$FR FAKE_LOGIN=someone-else PATH="$FR:$PATH" "$JR" run 2>&1)
check "refuses to merge as anyone but merge_as" "! grep -q 'GH:pr merge' '$FR/gh.log' && grep -q 'not owner' '$log'"
touch "$HR/.local/state/jarvis/paused"; : > "$FR/gh.log"; out=$(R run)
check "jarvis-ctl pause stops merges" "! grep -q 'GH:pr merge' '$FR/gh.log' && grep -q 'Jarvis is paused' '$log'"
rm -f "$HR/.local/state/jarvis/paused"
out=$(R status)
check "status shows on/off, login, repos and recent log" "grep -q 'jarvis-release: ON' <<<\"\$out\" && grep -q 'acme/shop→main' <<<\"\$out\" && grep -q 'recent:' <<<\"\$out\""
out=$(R pause); : > "$FR/gh.log"; out=$(R run)
check "pause: off again, nothing merges" "jq -e '.enabled == false' '$HR/.config/jarvis/release.json' >/dev/null && ! grep -q 'GH:pr merge' '$FR/gh.log' && grep -q 'disable --now jarvis-release.timer' '$FR/systemctl.log'"
