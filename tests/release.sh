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
 "open_release_prs": false, "prune_branches": false,
 "repos": [{"repo": "shop", "base": "main", "vercel": ["shop-web"]}, {"repo": "acme/other", "base": "master", "vercel": ["other"]}]}
EOF

check "jarvis-release parses and is executable" "python3 -c 'import ast,sys;ast.parse(open(sys.argv[1]).read())' '$JR' && [ -x '$JR' ]"
check "shipped config: off, valid JSON, no company's projects in it" "jq -e '.enabled == false and (.repos | length) == 0' '$FR/shipped.json' >/dev/null"
check "the team's list (modules/work/extras/release.team.json.tmpl): off, every DEPLOYS.md project, valid JSON" "jq -e '.enabled == false and (.repos | length) >= 19 and ([.repos[].vercel[]] | index(\"emily-assistant\")) and ([.repos[].vercel[]] | index(\"leite-do-campo-driver-app\"))' '$FR/team.json' >/dev/null"
check "shipped configs: release PRs and branch cleanup are on by default" "jq -e '.open_release_prs == true and .prune_branches == true' '$FR/shipped.json' '$FR/team.json' >/dev/null"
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

# branch cleanup (prune_branches): a separate fake gh with one repo and every kind of branch
FP=$T/fake-prune; mkdir -p "$FP"
cat > "$FP/gh" <<'FAKE'
#!/usr/bin/env bash
printf 'GH:%s\n' "$*" >> "$FAKE_REL/prune-gh.log"
case "$*" in
"api user --jq .login") echo owner ;;
"repo list acme -L 1000 --no-archived"*) echo '[{"nameWithOwner":"acme/shop","defaultBranchRef":{"name":"main"}}]' ;;
"api --paginate repos/acme/shop/branches"*) printf '%s\t%s\t%s\n' main s-main false dev s-dev false feat/done s-done false \
  feat/open s-open false feat/stack s-stack false feat/young s-young false feat/old s-old false feat/work s-work false \
  release/x s-rel false locked s-lock true ;;
"pr list -R acme/shop --state open -L"*) echo '[{"headRefName":"feat/open","baseRefName":"dev"},{"headRefName":"feat/on-stack","baseRefName":"feat/stack"}]' ;;
"pr list -R acme/shop --state merged"*) echo '[{"headRefName":"feat/done","headRefOid":"s-done","baseRefName":"dev"},{"headRefName":"feat/work","headRefOid":"s-older","baseRefName":"dev"}]' ;;
"api repos/acme/shop/compare/"*) case $2 in *s-young|*s-old|*s-stack) echo 0 ;; *) echo 2 ;; esac ;;
"api repos/acme/shop/commits/s-young --jq"*) date -u +%Y-%m-%dT%H:%M:%SZ ;;
"api repos/acme/shop/commits/"*) echo 2020-01-01T00:00:00Z ;;
"api repos/acme/shop/git/ref/heads/feat/done "*) echo s-done ;;
"api repos/acme/shop/git/ref/heads/feat/old "*) echo s-old ;;
"pr list -R acme/shop --state open --head"*|"pr list -R acme/shop --state open --base"*) echo '[]' ;;
esac
exit 0
FAKE
chmod +x "$FP/gh"; cp "$FR/vercel" "$FR/systemctl" "$FP/" 2>/dev/null
P() { HOME=$HR FAKE_REL=$FR PATH="$FP:$PATH" "$JR" "$@" 2>&1 || true; }
jq '.prune_keep = ["release/*"] | .merge_as = "owner"' "$HR/.config/jarvis/release.json" > "$FR/c" && cp "$FR/c" "$HR/.config/jarvis/release.json"
: > "$FR/prune-gh.log"; out=$(P prune --dry-run)
check "prune --dry-run: lists what would go, deletes nothing" "grep -q 'would delete branch feat/done' <<<\"\$out\" && ! grep -q 'GH:api -X DELETE' '$FR/prune-gh.log'"
: > "$FR/prune-gh.log"; : > "$FR/audit.log"; out=$(P prune)
gone=$(grep '^GH:api -X DELETE' "$FR/prune-gh.log" | sed 's|.*/heads/||' | sort | tr '\n' ' ')
check "prune deletes only merged branches: a merged PR's exact tip, or nothing outside dev/main and a day old" "[ '$gone' = 'feat/done feat/old ' ]" || echo "      deleted: $gone"
check "prune keeps dev/main, protected, prune_keep, open PR heads and bases, young and unmerged branches" "! grep -qE 'heads/(main|dev|locked|release/x|feat/open|feat/stack|feat/young|feat/work)\$' '$FR/prune-gh.log'"
check "every deleted branch is in the log and audit log with its sha and how to bring it back" "grep -q 'deleted branch feat/old at s-old .*git/refs -f ref=refs/heads/feat/old -f sha=s-old' '$log' && [ \$(grep -c '^release-prune ' '$FR/audit.log') = 3 ]"
touch "$HR/.local/state/jarvis/paused"; : > "$FR/prune-gh.log"; out=$(P prune)
check "prune refuses while Jarvis is paused" "! grep -q 'GH:api -X DELETE' '$FR/prune-gh.log' && grep -q paused <<<\"\$out\""
rm -f "$HR/.local/state/jarvis/paused"
jq '.enabled = true | .repos = [] | .prune_branches = true' "$HR/.config/jarvis/release.json" > "$FR/c" && cp "$FR/c" "$HR/.config/jarvis/release.json"
jq '.last_prune = 0' "$HR/.local/state/jarvis/release-state.json" > "$FR/st" && cp "$FR/st" "$HR/.local/state/jarvis/release-state.json"
: > "$FR/prune-gh.log"; out=$(P run); out2=$(P run)
check "run: prunes once a day when prune_branches is on, not every tick" "[ \$(grep -c '^GH:repo list' '$FR/prune-gh.log') = 1 ]"
jq '.prune_branches = false | .last_prune = 0' "$HR/.config/jarvis/release.json" > "$FR/c" && cp "$FR/c" "$HR/.config/jarvis/release.json"
jq '.last_prune = 0' "$HR/.local/state/jarvis/release-state.json" > "$FR/st" && cp "$FR/st" "$HR/.local/state/jarvis/release-state.json"
: > "$FR/prune-gh.log"; out=$(P run)
check "run: prune_branches false is respected: no cleanup" "! grep -q '^GH:repo list' '$FR/prune-gh.log'"
jq 'del(.prune_branches)' "$HR/.config/jarvis/release.json" > "$FR/c" && cp "$FR/c" "$HR/.config/jarvis/release.json"
: > "$FR/prune-gh.log"; out=$(P run)
check "run: a release.json that doesn't mention prune_branches has it on" "grep -q '^GH:repo list' '$FR/prune-gh.log'"

# What branch cleanup may delete, on a real git repository: the fake gh answers from it, and a deletion really happens.
GR=$T/prune-real; mkdir -p "$GR/bin"; HP=$GR/home; mkdir -p "$HP/.config/jarvis" "$HP/.local/bin"
cp "$HR/.local/bin/jarvis-log" "$HR/.local/bin/jarvis-notify" "$HP/.local/bin/"
cat > "$GR/bin/gh" <<'FAKE'
#!/usr/bin/env bash
printf 'GH:%s\n' "$*" >> "$REAL/gh.log"
g() { git -C "$REAL/hub.git" "$@"; }
unq() { printf '%b' "${1//%/\\x}"; }
arg() { local k=$1; shift; while [ $# -gt 0 ]; do [ "$1" = "$k" ] && { echo "$2"; return; }; shift; done; }
[ -n "${FAIL_ON:-}" ] && [[ "$*" == *"$FAIL_ON"* ]] && { echo "HTTP 502" >&2; exit 1; }
case "$*" in
"api user --jq .login") echo owner ;;
"repo list acme"*) echo '[{"nameWithOwner":"acme/Shop","defaultBranchRef":{"name":"main"}}]' ;;
"api --paginate repos/acme/Shop/branches"*) g for-each-ref refs/heads --format='%(refname:lstrip=2)%09%(objectname)' | awk -F'\t' '{print $0 "\t" ($1 == "locked" ? "true" : "false")}'
  if [ -n "${AFTER_LIST:-}" ]; then bash -c "$AFTER_LIST"; fi ;;
"pr list -R acme/shop --base live"*) echo '[]' ;;   # the release pass itself
"pr list"*"--state open --head"*) jq -c --arg b "$(arg --head "$@")" 'map(select(.headRefName == $b))' "$REAL/open.json" ;;
"pr list"*"--state open --base"*) jq -c --arg b "$(arg --base "$@")" 'map(select(.baseRefName == $b))' "$REAL/open.json" ;;
"pr list"*"--state open"*) cat "${OPEN_LIST:-$REAL/open.json}" ;;
"pr list"*"--state merged"*) cat "$REAL/merged.json" ;;
"api repos/acme/Shop/compare/"*) r=${2#*/compare/}; r=${r//%2F//}; g rev-list --count "${r%...*}..${r#*...}" ;;
"api repos/acme/Shop/commits/"*) TZ=UTC g log -1 --date=format-local:%Y-%m-%dT%H:%M:%SZ --format=%cd "${2##*/}" ;;
"api repos/acme/Shop/git/ref/heads/"*) g rev-parse --verify -q "refs/heads/$(unq "${2#*/ref/heads/}")" ;;
"api -X DELETE repos/acme/Shop/git/refs/heads/"*) g update-ref -d "refs/heads/$(unq "${4#*/refs/heads/}")" ;;
esac
FAKE
chmod +x "$GR/bin/gh"
real_repo() {   # every kind of branch, old unless it says so; EXPECT is what may go
  rm -rf "$GR/hub.git" "$GR/w"; git init -q --bare "$GR/hub.git"; git init -q -b main "$GR/w"
  ( cd "$GR/w"; git config user.name T; git config user.email t@example.com
    export GIT_AUTHOR_DATE=2020-01-01T00:00:00Z GIT_COMMITTER_DATE=2020-01-01T00:00:00Z
    c() { echo "$1" > "$1.txt"; git add .; git commit -qm "$1"; }
    b() { git switch -q -c "$1" "${2:-dev}"; }
    into() { git switch -q "$1"; git merge -q --no-ff -m "merge $2" "$2"; }
    c start; git branch live; git branch staging; git branch Production; git branch locked; git branch release/keep
    b dev main; c devbase
    b feat/merged; c m1; into dev feat/merged                     # merged into dev, as a merge commit
    b hotfix/live main; c h1; into main hotfix/live               # merged into the production branch
    b feat/squashed; c s1; git switch -q dev; git merge -q --squash feat/squashed; git commit -qm "squash"   # squashed: its PR says so
    b feat/unmerged; c u1                                         # never merged
    b feat/half; c p1; into dev feat/half; git switch -q feat/half; c p2      # merged once, more work since
    b feat/parent; c q1; b feat/child feat/parent; c q2; into feat/parent feat/child   # its PR went into a branch that isn't merged
    git branch feat/open-head feat/merged; git branch feat/open-base feat/merged       # merged, but an open PR uses them
    git branch 'we/ird#name' feat/merged
    unset GIT_AUTHOR_DATE GIT_COMMITTER_DATE
    b feat/fresh; c f1; into dev feat/fresh                       # merged a minute ago, no PR
    git push -q "$GR/hub.git" --all ) >/dev/null 2>&1
  t() { git -C "$GR/hub.git" rev-parse "refs/heads/$1"; }
  jq -n --arg s "$(t feat/squashed)" --arg h "$(git -C "$GR/hub.git" rev-parse feat/half~1)" --arg c "$(t feat/child)" \
    '[{headRefName:"feat/squashed",headRefOid:$s,baseRefName:"dev"},{headRefName:"feat/half",headRefOid:$h,baseRefName:"dev"},{headRefName:"feat/child",headRefOid:$c,baseRefName:"feat/parent"}]' > "$GR/merged.json"
  echo '[{"number":1,"headRefName":"feat/open-head","baseRefName":"dev"},{"number":2,"headRefName":"other","baseRefName":"feat/open-base"}]' > "$GR/open.json"
  rm -f "$HP/.local/state/jarvis/release-state.json"; : > "$GR/gh.log"
  git -C "$GR/hub.git" for-each-ref refs/heads --format='%(refname:lstrip=2) %(objectname)' | sort > "$GR/before"
}
EXPECT='feat/merged feat/squashed hotfix/live we/ird#name '
G() { HOME=$HP REAL=$GR FAKE_REL=$FR PATH="$GR/bin:$FR:$PATH" "$JR" "$@" 2>&1 || true; }
went() { git -C "$GR/hub.git" for-each-ref refs/heads --format='%(refname:lstrip=2) %(objectname)' | sort | comm -23 "$GR/before" - | cut -d' ' -f1 | tr '\n' ' '; }
lost() {   # commits of the deleted branches that are in neither dev nor main, other than the squashed one's
  local n s; for n in $(went); do s=$(awk -v n="$n" '$1 == n {print $2}' "$GR/before"); [ "$n" = feat/squashed ] || git -C "$GR/hub.git" rev-list "$s" ^dev ^main; done; }
echo '{"enabled": true, "merge_as": "owner", "org": "acme", "open_release_prs": false, "prune_keep": ["release/*"], "repos": [{"repo": "shop", "base": "live", "vercel": []}]}' > "$HP/.config/jarvis/release.json"
real_repo; G run >/dev/null
check "real repo, cleanup on by default: exactly the fully merged branches go" "[ \"\$(went)\" = '$EXPECT' ]" || echo "      went: $(went)"
check "real repo: no commit is lost with them" "[ -n \"\$(went)\" ] && [ -z \"\$(lost)\" ]"
check "real repo: main, dev, the configured production branch (any capitals), staging, protected and kept ones stay" "for x in main dev live Production staging locked release/keep; do git -C '$GR/hub.git' rev-parse -q --verify refs/heads/\$x >/dev/null || exit 1; done"
check "real repo: a branch with an open PR from or into it stays, though merged" "git -C '$GR/hub.git' rev-parse -q --verify refs/heads/feat/open-head >/dev/null && git -C '$GR/hub.git' rev-parse -q --verify refs/heads/feat/open-base >/dev/null"
check "real repo: a PR merged into another unmerged branch doesn't count as merged" "git -C '$GR/hub.git' rev-parse -q --verify refs/heads/feat/child >/dev/null"
real_repo; w=$(git -C "$GR/hub.git" rev-parse feat/unmerged)
AFTER_LIST="git -C '$GR/hub.git' update-ref refs/heads/feat/merged $w" G prune >/dev/null
check "real repo: new work pushed while it was looking keeps the branch" "[ \"\$(git -C '$GR/hub.git' rev-parse refs/heads/feat/merged)\" = $w ]"
real_repo; cp "$GR/open.json" "$GR/early.json"; jq '. + [{"number":3,"headRefName":"hotfix/live","baseRefName":"main"}]' "$GR/early.json" > "$GR/open.json"
OPEN_LIST=$GR/early.json G prune >/dev/null
check "real repo: a PR opened while it was looking keeps the branch" "git -C '$GR/hub.git' rev-parse -q --verify refs/heads/hotfix/live >/dev/null && ! git -C '$GR/hub.git' rev-parse -q --verify refs/heads/feat/merged >/dev/null"
for f in "--state open" "--state merged" "/branches" "/git/ref/" "--head"; do
  real_repo; FAIL_ON=$f G prune >/dev/null
  check "real repo: GitHub failing on '$f' deletes nothing" "[ -z \"\$(went)\" ]"
done
real_repo; jq -n '[range(1000) | {number: ., headRefName: "x\(.)", baseRefName: "dev"}]' > "$GR/many.json"; OPEN_LIST=$GR/many.json G prune >/dev/null
check "real repo: more open PRs than it can read deletes nothing" "[ -z \"\$(went)\" ]"
real_repo; jq '.prune_branches = false' "$HP/.config/jarvis/release.json" > "$GR/c" && cp "$GR/c" "$HP/.config/jarvis/release.json"; G run >/dev/null
check "real repo: prune_branches false deletes nothing" "[ -z \"\$(went)\" ]"

# release_scope "org" (opt-in), release_skip and open_release_prs: every repo of the org, a release PR when dev is ahead
FS=$T/fake-scope; mkdir -p "$FS"
cat > "$FS/gh" <<'FAKE'
#!/usr/bin/env bash
printf 'GH:%s\n' "$*" >> "$FAKE_REL/scope-gh.log"
case "$*" in
"api user --jq .login") echo owner ;;
"repo list acme -L 1000 --no-archived"*) echo '[{"nameWithOwner":"acme/shop","defaultBranchRef":{"name":"main"}},{"nameWithOwner":"acme/extra","defaultBranchRef":{"name":"main"}},{"nameWithOwner":"acme/skipme","defaultBranchRef":{"name":"main"}},{"nameWithOwner":"acme/empty","defaultBranchRef":null}]' ;;
"pr list"*) echo '[]' ;;
"api repos/acme/extra/compare/main...dev"*) echo '3 2' ;;
"api repos/acme/shop/compare/main...dev"*) echo '0 0' ;;
"api repos/"*"/compare/"*) exit 1 ;;
"pr create"*) echo "https://github.com/acme/extra/pull/9" ;;
esac
exit 0
FAKE
chmod +x "$FS/gh"; cp "$FR/vercel" "$FR/systemctl" "$FS/" 2>/dev/null
S() { HOME=$HR FAKE_REL=$FR PATH="$FS:$PATH" "$JR" "$@" 2>&1 || true; }
jq '.enabled = true | .merge_as = "owner" | .prune_branches = false | .repos = [{"repo":"shop","base":"main","vercel":["shop-web"]}] | .release_scope = "org" | .release_skip = ["skipme"] | .open_release_prs = true' \
  "$HR/.config/jarvis/release.json" > "$FR/c" && cp "$FR/c" "$HR/.config/jarvis/release.json"
jq '.last_open_check = 0 | .org_repos = {}' "$HR/.local/state/jarvis/release-state.json" > "$FR/st" && cp "$FR/st" "$HR/.local/state/jarvis/release-state.json"
: > "$FR/scope-gh.log"; out=$(S run --dry-run)
check "open_release_prs --dry-run: says it would open one, opens nothing" "grep -q 'acme/extra: would open Release: dev to production' '$log' && ! grep -q '^GH:pr create' '$FR/scope-gh.log'"
: > "$FR/scope-gh.log"; : > "$FR/audit.log"; out=$(S run)
check "release_scope org: the org's other repos are checked too, release_skip and repos with no branch are not" "grep -q '^GH:pr list -R acme/extra --base main' '$FR/scope-gh.log' && ! grep -q 'acme/skipme' '$FR/scope-gh.log' && ! grep -q 'acme/empty' '$FR/scope-gh.log'"
check "open_release_prs: a dev -> main PR where dev is ahead and none is open, none where dev is level" "grep -q '^GH:pr create -R acme/extra --base main --head dev' '$FR/scope-gh.log' && ! grep -q '^GH:pr create -R acme/shop' '$FR/scope-gh.log' && grep -q '^release-open-pr ' '$FR/audit.log'"
: > "$FR/scope-gh.log"; out=$(S run)
check "open_release_prs: looks again only every 30 minutes; the org list is cached" "! grep -qE '^GH:(pr create|repo list)' '$FR/scope-gh.log'"
jq '.release_scope = "listed" | .open_release_prs = false' "$HR/.config/jarvis/release.json" > "$FR/c" && cp "$FR/c" "$HR/.config/jarvis/release.json"
: > "$FR/scope-gh.log"; out=$(S run)
jq 'del(.open_release_prs)' "$HR/.config/jarvis/release.json" > "$FR/c" && cp "$FR/c" "$FR/conf-unset"
check "open_release_prs false is respected: no PR is opened" "jq '.last_open_check = 0' '$HR/.local/state/jarvis/release-state.json' > '$FR/st' && cp '$FR/st' '$HR/.local/state/jarvis/release-state.json'; : > '$FR/scope-gh.log'; S run >/dev/null; ! grep -q 'compare/main...dev' '$FR/scope-gh.log'"
cp "$HR/.config/jarvis/release.json" "$FR/conf-false"; cp "$FR/conf-unset" "$HR/.config/jarvis/release.json"; : > "$FR/scope-gh.log"; out=$(S run)
check "open_release_prs: on when release.json doesn't mention it" "grep -q 'acme/shop/compare/main...dev' '$FR/scope-gh.log'"
cp "$FR/conf-false" "$HR/.config/jarvis/release.json"; : > "$FR/scope-gh.log"; out=$(S run)
check "default (listed): only the repos in release.json" "! grep -q 'acme/extra' '$FR/scope-gh.log'"

# weekly releases (release_day, or better.json's rules when its org is this one): one dev -> production PR a week per repo
FW=$T/fake-weekly; mkdir -p "$FW"; cp "$FR/vercel" "$FR/systemctl" "$FW/"
cat > "$FW/gh" <<'FAKE'
#!/usr/bin/env bash
printf 'GH:%s\n' "$*" >> "$FAKE_REL/weekly-gh.log"
r=$(grep -o 'acme/[a-z]*' <<<"$*" | head -1); r=${r#acme/}
case "$*" in
"api user --jq .login") echo owner ;;
"api repos/"*"/collaborators/"*) exit 0 ;;
"api repos/acme/level/compare/"*) echo '{"ahead":0,"files":[],"commits":[]}' ;;
"api repos/acme/"*"/compare/"*) echo '{"ahead":3,"files":["app/a.ts","db/migrations/7_notes.sql"],"commits":[{"m":"fix","p":1},{"m":"Merge pull request #41 from acme/loop/x\n\nThe basket says what to do for @sam","p":2},{"m":"Faster map (#42)","p":1}]}' ;;
"pr list"*) cat "$FAKE_REL/weekly-$r.json" 2>/dev/null || echo '[]' ;;
"pr create"*) echo "https://github.com/acme/$r/pull/9"; printf '%s' "$*" > "$FAKE_REL/weekly-body-$r"
  h=dev; echo "[{\"number\":9,\"title\":\"Release\",\"url\":\"u\",\"isDraft\":false,\"author\":{\"login\":\"sam\"},\"headRefName\":\"$h\",\"headRefOid\":\"h9\",\"baseRefName\":\"main\",\"labels\":[],\"mergeable\":\"MERGEABLE\",\"isCrossRepository\":false}]" > "$FAKE_REL/weekly-$r.json" ;;
"pr merge"*) rm -f "$FAKE_REL/weekly-$r.json" ;;
"pr view"*mergeCommit) echo '{"mergeCommit":{"oid":"mmmmmmmmmmmmmmmm"}}' ;;
esac
exit 0
FAKE
chmod +x "$FW/gh"
cat > "$FR/better.json" <<'J'
{"rules":{"org":"acme","release_day":"Tue","release_hour":9},"projects":[{"key":"shop","repo":"acme/shop"},{"key":"level","repo":"acme/level"},
 {"key":"kit","repo":"acme/kit","release_merge":false},{"key":"gone","repo":"acme/gone","retired":"finished","enabled":false},{"key":"later","repo":"acme/later","enabled":false}]}
J
cp "$HR/.local/state/jarvis/release-state.json" "$FR/st-before-weekly"; cp "$HR/.config/jarvis/release.json" "$FR/conf-before-weekly"
W() { local at=$1; shift; jq '.last_open_check = 0' "$HR/.local/state/jarvis/release-state.json" > "$FR/st" && cp "$FR/st" "$HR/.local/state/jarvis/release-state.json"
  : > "$FR/weekly-gh.log"; HOME=$HR FAKE_REL=$FR JARVIS_BETTER_CONF=$FR/better.json JARVIS_RELEASE_NOW=$at PATH="$FW:$PATH" "$JR" "$@" 2>&1 || true; }
jq '.repos = [{"repo":"shop","base":"main","vercel":[]}] | .release_scope = "listed" | .open_release_prs = true | .release_skip = []' "$HR/.config/jarvis/release.json" > "$FR/c" && cp "$FR/c" "$HR/.config/jarvis/release.json"
out=$(W 2026-12-28T10:00:00 run)
check "weekly: nothing is opened before the day, even with open_release_prs on" "! grep -q '^GH:pr create' '$FR/weekly-gh.log'"
echo '[{"number":5,"title":"Dev","url":"u","isDraft":false,"author":{"login":"sam"},"headRefName":"dev","headRefOid":"h5","baseRefName":"main","labels":[],"mergeable":"MERGEABLE","isCrossRepository":false}]' > "$FR/weekly-shop.json"
out=$(W 2026-12-28T11:00:00 run)
check "weekly: a dev PR somebody opened early waits, and says how to hurry it" "grep -q 'weekly release is Tue 09:00' '$log' && ! grep -q '^GH:pr merge' '$FR/weekly-gh.log'"
rm "$FR/weekly-shop.json"; out=$(W 2026-12-29T09:05:00 run)
check "weekly: on the day each repo gets one PR; level, retired and paused ones get none" "[ \$(grep -c '^GH:pr create' '$FR/weekly-gh.log') = 2 ] && grep -q '^GH:pr create -R acme/shop' '$FR/weekly-gh.log' && grep -q '^GH:pr create -R acme/kit' '$FR/weekly-gh.log'"
check "weekly: the PR lists the merged PRs and the database files, and pings nobody" "grep -q -- '- #41 The basket' '$FR/weekly-body-shop' && grep -q -- '- #42 Faster map' '$FR/weekly-body-shop' && grep -q '7_notes.sql' '$FR/weekly-body-shop' && ! grep -q '@sam' '$FR/weekly-body-shop'"
out=$(W 2026-12-29T09:10:00 run)
check "weekly: the next pass merges it, and leaves a release_merge false one for a person" "grep -q '^GH:pr merge 9 -R acme/shop --merge' '$FR/weekly-gh.log' && ! grep -q '^GH:pr merge 9 -R acme/kit' '$FR/weekly-gh.log' && grep -q 'a person merges' '$log'"
out=$(W 2026-12-31T12:00:00 run)
check "weekly: more work on dev the same week opens no second PR" "! grep -q '^GH:pr create' '$FR/weekly-gh.log'"
out=$(W 2027-01-04T12:00:00 run); a=$(grep -c '^GH:pr create' "$FR/weekly-gh.log"); out=$(W 2027-01-07T12:00:00 run)
check "weekly: the next week has its own, also when the machine was off on the day" "[ $a = 0 ] && grep -q '^GH:pr create -R acme/shop' '$FR/weekly-gh.log'"
rm -f "$FR"/weekly-*.json; out=$(W 2027-01-08T12:00:00 now shop)
check "jarvis-release now: opens the PR and labels it release, without waiting for the day" "grep -q '^GH:pr create -R acme/shop' '$FR/weekly-gh.log' && grep -q '^GH:pr edit 9 -R acme/shop --add-label release' '$FR/weekly-gh.log'"
jq '.org = "other"' "$FR/conf-before-weekly" > "$HR/.config/jarvis/release.json"; out=$(W 2027-01-08T12:00:00 status)
check "weekly: another org's better.json changes nothing here" "! grep -q 'weekly releases' <<<\"\$out\""
cp "$FR/conf-before-weekly" "$HR/.config/jarvis/release.json"; cp "$FR/st-before-weekly" "$HR/.local/state/jarvis/release-state.json"
