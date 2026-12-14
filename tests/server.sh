# shellcheck shell=bash
export JARVIS_WEEKEND=1   # agent-run tests must not depend on the day of the week (weekends-off guard)
# tests/server.sh — sourced by tests/run.sh (uses its ok/bad/check/leftovers, $KIT, $T). Installs --profile server into a
# throwaway HOME with the notifier in dry-run mode, then drives the real scripts with a fake `claude` and a fake `gh`
# and a local bare git repo as "origin": nothing reaches GitHub, Vercel, Google or Anthropic, and no real unit is touched.
H5=$T/home-server; mkdir -p "$H5"
FB=$T/fakebin; mkdir -p "$FB"
cat > "$FB/claude" <<'FAKE'
#!/usr/bin/env bash
# fake claude: logs its args and whether any secret reached it; answers like `claude -p --output-format json`
L=$FAKE_DIR/claude-calls.log
{ printf 'ARGS:'; for a in "$@"; do printf ' [%s]' "${a//$'\n'/ }"; done; echo; printf 'SECRET_ENV:%s\n' "$(env | grep -cE '^(JARVIS_GITHUB_TOKEN|GH_TOKEN|JARVIS_VERCEL_TOKEN|JARVIS_GIT_TOKEN)=')"; } >> "$L"
mode=$(cat "$FAKE_DIR/mode" 2>/dev/null || echo ok)
case $mode in
limit) echo "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":true,\"result\":\"Claude AI usage limit reached|$(( $(date +%s) + 3600 ))\",\"total_cost_usd\":0}"; exit 1 ;;
sleep) sleep 2 ;;
commit)   # behave like an agent: a jarvis/pdm-* branch in the repo's own checkout (no worktrees), one commit, a PR description
  git fetch -q origin 2>/dev/null
  echo "checkout-at-start:$(git branch --show-current) dirty:$(git status --porcelain | wc -l)" >> "$L"
  git switch -q -c jarvis/pdm-meta origin/dev && echo '<title>Better title</title>' > head.html &&
    git add head.html && git -c user.name=t -c user.email=t@example.com commit -qm "SEO: better title" &&
    printf 'SEO: better title for the home page\n\nWhat changed: the title.\n' > "$HOME/.local/share/jarvis/agents/pdm/pr/pdm-meta.pr.md"
  echo "push-attempt-rc:$(git push -q origin jarvis/pdm-meta 2>/dev/null; echo $?)" >> "$L"
  mkdir -p .next ;;   # left on the branch with a build folder: jarvis-agent must put the checkout back
esac
r=$'SPOKEN: Done, one branch ready.\nBRANCH: jarvis/pdm-meta\n---\n# Report\nAll fine.'
[ "$mode" = report ] && r='{"summary":"PDM is fine.","shipped":[],"errors":"none","seo":"no data","waiting":[],"next_tasks":[{"kind":"task","task":"Add alt text to the hero image","why":"lighthouse"}],"feedback_for_agent":"Keep PRs small."}'
jq -cn --arg r "$r" '{type:"result", subtype:"success", is_error:false, result:$r, usage:{input_tokens:10, output_tokens:5}, total_cost_usd:0.01, duration_ms:5}'
FAKE
cat > "$FB/gh" <<'FAKE'
#!/usr/bin/env bash
printf 'GH:%s TOKEN:%s\n' "$*" "${GH_TOKEN:+set}" >> "$FAKE_DIR/gh-calls.log"
case "$1 $2" in
"pr create") echo "https://github.com/example/real-estate-explorer/pull/7" ;;
"pr list") [[ " $* " == *" merged "* || " $* " == *" open "* ]] && [[ " $* " != *" --head "* ]] && echo "[]" ;;
"pr view") # gh pr view N -R org/repo --json state,mergedAt: the state from $FAKE_DIR/pr-states.json ("org/repo#N"), else OPEN
  jq -c --arg k "$5#$3" '.[$k] // {"state":"OPEN","mergedAt":null}' "$FAKE_DIR/pr-states.json" 2>/dev/null || echo '{"state":"OPEN","mergedAt":null}' ;;
"api "*) echo "[]" ;;
esac
exit 0
FAKE
chmod +x "$FB/claude" "$FB/gh"
export FAKE_DIR=$T
S5() { HOME=$H5 PATH="$FB:$H5/.local/bin:$PATH" "$@"; }
S5out() { S5 "$@" 2>&1 || true; }   # output only (run.sh uses pipefail; some commands exit 1 by design)

before=$(find "$ME_HOME/.config/jarvis" "$ME_HOME/.local/bin" "$ME_HOME/.config/systemd/user" -maxdepth 1 -newer "$KIT/install.sh" 2>/dev/null | sort | md5sum)
"$KIT/install.sh" --profile server --dry-run --yes > "$T/server-dry.log" 2>&1; rc=$?
after=$(find "$ME_HOME/.config/jarvis" "$ME_HOME/.local/bin" "$ME_HOME/.config/systemd/user" -maxdepth 1 -newer "$KIT/install.sh" 2>/dev/null | sort | md5sum)
check "server dry run on your real HOME exits 0 and writes nothing" "[ $rc = 0 ] && [ '$before' = '$after' ] && [ ! -e '$ME_HOME/jarvis-data' ] && [ ! -e '$ME_HOME/.config/jarvis/server.json' ]"
S5 "$KIT/install.sh" --profile server --yes --no-systemd --notifier dryrun > "$T/server.log" 2>&1; rc=$?
check "server install exits 0" "[ $rc = 0 ]"
E=$H5/.config/jarvis/kit.env
check "kit.env: headless, notifier dryrun, 3 agents, Lisbon, PRs into dev only" "grep -q '^JARVIS_HEADLESS=\"1\"' '$E' && grep -q '^JARVIS_NOTIFIER=\"dryrun\"' '$E' && grep -q '^JARVIS_MAX_AGENTS=\"3\"' '$E' && grep -q '^JARVIS_TZ=\"Europe/Lisbon\"' '$E' && grep -q '^JARVIS_PR_ALLOWED_BASES=\"dev\"' '$E' && grep -q '^JARVIS_MODULES=\"server\"' '$E'"
check "headless scripts installed (borrowed from core/agents/work)" "(for f in jarvis-agent jarvis-claude jarvis-do jarvis-notify jarvis-ctl jarvis-night jarvis-backlog jarvis-autopilot jarvis-report-fixer jarvis-server jarvis-status jarvis-display jtask; do [ -x '$H5/.local/bin/'\$f ] || exit 1; done)"
check "no desktop/voice parts installed" "[ ! -e '$H5/.local/bin/say' ] && [ ! -e '$H5/.local/bin/voice-command' ] && [ ! -e '$H5/.local/bin/jarvis-hud' ] && [ ! -e '$H5/.config/hypr/jarvis-kit.lua' ] && [ ! -d '$H5/.config/omarchy' ] && [ ! -e '$H5/.config/say/voice' ]"
check "server persona (not the laptop one)" "grep -q 'autonomous background engineer for .*product team' '$H5/.config/jarvis/persona.md'"
check "PDM and PGOU first and on, Germany on (register refresh); the rest off" "jq -e '(.agents|keys_unsorted[0:2]) == [\"pdm\",\"pgou\"] and .agents.pdm.enabled and .agents.pgou.enabled and .agents.de.enabled and ([.agents[] | select(.enabled)] | length) == 3' '$H5/.config/jarvis/server.json' >/dev/null"
check "secrets.env created, mode 600, empty values" "[ \"\$(stat -c %a '$H5/.config/jarvis/secrets.env')\" = 600 ] && ! grep -qE '^[A-Z_]+=.+' '$H5/.config/jarvis/secrets.env'"
check "one data dir: share/ and state/ link into ~/jarvis-data" "[ \"\$(readlink '$H5/.local/share/jarvis')\" = '$H5/jarvis-data/share' ] && [ \"\$(readlink '$H5/.local/state/jarvis')\" = '$H5/jarvis-data/state' ]"
check "automerge is OFF by default (and every category off)" "jq -e '.enabled == false and ([.categories[] | select(.enabled)] | length) == 0' '$H5/.config/jarvis/server/automerge.json' >/dev/null"
check "timers rendered with Europe/Lisbon (daily report 07:00)" "grep -q 'OnCalendar=\*-\*-\* 07:00:00 Europe/Lisbon' '$H5/.config/systemd/user/jarvis-daily-report.timer'"
if command -v systemd-analyze >/dev/null; then
  check "every OnCalendar parses (systemd-analyze calendar)" "(for f in '$H5'/.config/systemd/user/jarvis-*.timer; do c=\$(sed -n 's/^OnCalendar=//p' \"\$f\"); [ -z \"\$c\" ] && continue; systemd-analyze calendar \"\$c\" >/dev/null 2>&1 || { echo \"bad: \$f \$c\"; exit 1; }; done)"
fi
# The desktop rule: on the server, every desktop call goes through jarvis-notify. Scripts allowed to mention desktop
# commands: jarvis-notify (its desktop sink), jarvis-agent (`open`, guarded), jarvis-ctl (laptop switches), jarvis-jobs (guarded).
dc=$(cd "$H5/.local/bin" && grep -lE '(^|[^-a-z])(notify-send|hyprctl|wtype|wl-copy|pw-play|omarchy launch|omarchy-[a-z])|/say( |$)|bin/say\b' -- * 2>/dev/null | grep -vxE 'jarvis-notify|jarvis-agent|jarvis-ctl|jarvis-jobs|jarvis-kit' || true)
check "no direct desktop calls in server scripts (all go through jarvis-notify)" "[ -z '$dc' ]" || echo "      $dc"
l=$(leftovers "$H5"); check "no author paths / placeholders / secrets left" "[ -z \"\$l\" ]" || echo "$l" | sed 's/^/      /'
check "python scripts compile" "(for f in jarvis-server jarvis-status; do python3 -c 'import ast,sys;ast.parse(open(sys.argv[1]).read())' '$H5/.local/bin/'\$f || exit 1; done)"
check "bash scripts parse" "(for f in \$(grep -lE '^#!.*bash' '$H5'/.local/bin/*); do bash -n \"\$f\" || exit 1; done)"

# notifier: files only, nothing leaves the machine
S5 jarvis-notify --title "Smoke" --level ok --source test "hello from the test" 2>/dev/null
check "notifier (dry-run) writes inbox.jsonl + audit, sends nothing" "jq -e 'select(.title==\"Smoke\" and .level==\"ok\")' '$H5/.local/state/jarvis/inbox.jsonl' >/dev/null && grep -q '\"event\":\"notify\"' '$H5/.local/state/jarvis/audit.jsonl'"
fake_key="gh""p_abcdefghijklmnopqrstuvwxyz0123"   # built at run time so the kit itself never contains a key-shaped string
S5 jarvis-log test "token=$fake_key and https://user:pw@example.com/x"
check "audit log redacts key-shaped strings" "! grep -q 'ghp_abcdef' '$H5/.local/state/jarvis/audit.jsonl' && ! grep -q 'user:pw@' '$H5/.local/state/jarvis/audit.jsonl' && grep -q 'redacted' '$H5/.local/state/jarvis/audit.jsonl'"

# secrets file permissions are enforced
chmod 644 "$H5/.config/jarvis/secrets.env"
check "secrets.env readable by others → refused" "S5out jarvis-server check | grep 'mode 600' >/dev/null"
chmod 600 "$H5/.config/jarvis/secrets.env"
echo 'JARVIS_VERCEL_TOKEN=supersecretvalue123' >> "$H5/.config/jarvis/secrets.env"
check "jarvis-server check never prints a secret value" "! S5out jarvis-server check | grep supersecretvalue123 >/dev/null && S5out jarvis-server check | grep 'JARVIS_VERCEL_TOKEN set' >/dev/null"
sed -i '/supersecretvalue123/d' "$H5/.config/jarvis/secrets.env"

# kill switch + usage-limit pause (enforced in jarvis-claude, where every Claude call passes)
echo ok > "$T/mode"
S5 jarvis-ctl pause "test pause" >/dev/null
S5 jarvis-claude test -p hi >/dev/null 2>&1; rc=$?
check "paused: jarvis-claude refuses (exit 75) without calling claude" "[ $rc = 75 ] && ! grep -q 'ARGS: \[-p\] \[hi\]' '$T/claude-calls.log' 2>/dev/null"
S5 jarvis-ctl resume >/dev/null
check "resumed: jarvis-claude runs and logs usage" "[ \"\$(S5 jarvis-claude test -p hi)\" != '' ] && jq -e 'select(.feature==\"test\" and .ok)' '$H5/.local/state/jarvis/usage.jsonl' >/dev/null"
echo limit > "$T/mode"
S5 jarvis-claude test -p hi >/dev/null 2>&1; rc=$?
check "usage limit detected → exit 75 and paused until the reset time" "[ $rc = 75 ] && [ \"\$(jq -r .until '$H5/.local/state/jarvis/limited')\" -gt \$(date +%s) ] && grep -q '\"event\":\"usage-limit\"' '$H5/.local/state/jarvis/audit.jsonl'"
echo ok > "$T/mode"; n0=$(grep -c '^ARGS' "$T/claude-calls.log")
S5 jarvis-claude test -p again >/dev/null 2>&1; rc=$?
check "while limited, the next call is refused without calling claude" "[ $rc = 75 ] && [ \$(grep -c '^ARGS' '$T/claude-calls.log') = $n0 ] && S5 jarvis-ctl paused | grep 'usage limit until' >/dev/null"
S5 jarvis-server job queue >/dev/null 2>&1
check "jobs skip while limited (recorded as skipped)" "tail -1 '$H5/.local/state/jarvis/server/runs.jsonl' | jq -e '.status==\"skipped\"' >/dev/null"
S5 jarvis-ctl resume >/dev/null
check "resume clears the usage-limit pause" "! S5 jarvis-ctl paused >/dev/null"

# concurrency: with 1 slot, two calls run one after the other
sed -i 's/^JARVIS_MAX_AGENTS=.*/JARVIS_MAX_AGENTS="1"/' "$E"; echo sleep > "$T/mode"
t0=$(date +%s); S5 jarvis-claude c1 -p a >/dev/null 2>&1 & S5 jarvis-claude c2 -p b >/dev/null 2>&1; wait; t1=$(date +%s)
check "concurrency limit holds (1 slot: 2×2 s calls take ≥4 s)" "[ $((t1 - t0)) -ge 4 ]"
sed -i 's/^JARVIS_MAX_AGENTS=.*/JARVIS_MAX_AGENTS="3"/' "$E"
t0=$(date +%s); S5 jarvis-claude c3 -p a >/dev/null 2>&1 & S5 jarvis-claude c4 -p b >/dev/null 2>&1; wait; t1=$(date +%s)
check "3 slots: the same two calls run side by side" "[ $((t1 - t0)) -lt 4 ]"
echo ok > "$T/mode"

# a local "origin" for PDM with main + dev, cloned where jarvis-server expects it
O=$T/origin/real-estate-explorer.git; git init -q --bare "$O"; git -C "$O" symbolic-ref HEAD refs/heads/main
W=$T/seedrepo; git init -q -b main "$W"; echo hi > "$W/README.md"; git -C "$W" add . && git -C "$W" -c user.name=t -c user.email=t@example.com commit -qm init
git -C "$W" push -q "$O" main main:dev; mkdir -p "$H5/repos"; git clone -q "$O" "$H5/repos/real-estate-explorer"

# seed + one real task end to end: agent commits on a branch, can't push; Jarvis publishes it as a PR into dev
S5 jarvis-server seed pdm > "$T/seed.log" 2>&1
check "seed registers the agent and its session" "jq -e '.pdm.session and .pdm.base == \"dev\"' '$H5/.config/jarvis/agents.json' >/dev/null"
echo commit > "$T/mode"
JARVIS_GITHUB_TOKEN=test-not-a-real-token S5 jarvis-server task pdm "Improve the home page title" > "$T/task.log" 2>&1
check "agent ran headless with the server deny-rules and the browser MCP" "grep '^ARGS' '$T/claude-calls.log' | tail -1 | grep 'server/claude-settings.json' | grep 'mcp-browser.json' >/dev/null"
check "the agent's environment held no GitHub/Vercel secrets" "! grep -q '^SECRET_ENV:[1-9]' '$T/claude-calls.log'"
check "the agent couldn't push (pre-push hook)" "grep -q 'push-attempt-rc:1' '$T/claude-calls.log'"
check "Jarvis pushed the jarvis/* branch to origin" "git -C '$O' rev-parse -q --verify refs/heads/jarvis/pdm-meta >/dev/null"
check "…and opened the PR into dev (never main)" "grep -q 'GH:pr create -R [^ ]*/real-estate-explorer --base dev --head jarvis/pdm-meta' '$T/gh-calls.log' && ! grep -q -- '--base main' '$T/gh-calls.log' && grep -q 'TOKEN:set' '$T/gh-calls.log'"
check "PR recorded with the agent's title, nothing merged" "jq -e '.\"jarvis/pdm-meta\".pr' '$H5/.local/state/jarvis/server/published.json' >/dev/null && grep -q 'title SEO: better title for the home page' '$T/gh-calls.log' && ! grep -q 'pr merge' '$T/gh-calls.log'"
R5=$H5/repos/real-estate-explorer
check "no worktrees: the agent worked in the checkout, which is back on main, clean, without .next" "grep -q 'checkout-at-start:main dirty:0' '$T/claude-calls.log' && [ \"\$(git -C '$R5' branch --show-current)\" = main ] && [ -z \"\$(git -C '$R5' status --porcelain)\" ] && [ ! -e '$R5/.next' ] && [ \$(git -C '$R5' worktree list | wc -l) = 1 ] && [ ! -d '$H5/.local/share/jarvis/worktrees/pdm-meta' ]"
check "every step is in the audit log" "(for e in agent-run push pr-create notify; do grep -q \"\\\"event\\\":\\\"\$e\\\"\" '$H5/.local/state/jarvis/audit.jsonl' || exit 1; done)"
echo ok > "$T/mode"

# Jarvis itself may only push jarvis/* (the same hook), and refuses a base other than dev
git -C "$H5/repos/real-estate-explorer" fetch -q origin
check "pre-push hook: pushing to dev is refused even for Jarvis" "! git -C '$H5/repos/real-estate-explorer' -c core.hooksPath='$H5/.config/jarvis/git-hooks' push -q origin origin/dev:refs/heads/dev-copy 2>/dev/null"
jq '.agents.pdm.base = "main"' "$H5/.config/jarvis/server.json" > "$T/s.json" && cp "$T/s.json" "$H5/.config/jarvis/server.json"
JARVIS_GITHUB_TOKEN=x S5 jarvis-server publish pdm > "$T/pub.log" 2>&1
check "a PR base other than dev is refused" "grep -q '\"event\":\"publish-refused\"' '$H5/.local/state/jarvis/audit.jsonl'"
jq '.agents.pdm.base = "dev"' "$H5/.config/jarvis/server.json" > "$T/s.json" && cp "$T/s.json" "$H5/.config/jarvis/server.json"

# jobs: not configured / off are quiet; the daily report writes JSON + Markdown and feeds tomorrow's queue
check "errors job without a Vercel token says so (no Claude call)" "S5 jarvis-server job errors pdm 2>&1 | grep 'not configured' >/dev/null"
check "automerge job is off by default" "S5 jarvis-server job automerge pdm 2>&1 | grep 'off' >/dev/null"
echo report > "$T/mode"
JARVIS_GITHUB_TOKEN=x S5 jarvis-server job report pdm > "$T/report.log" 2>&1
RD=$H5/jarvis-data/reports/$(date +%F)
check "daily report: per-product JSON (schema) + Markdown + index for the Hub" "jq -e '.schema==\"jarvis-daily-report/1\" and .summary==\"PDM is fine.\"' '$RD/pdm.json' >/dev/null && [ -s '$RD/pdm.md' ] && jq -e '.schema==\"jarvis-daily-report-index/1\" and (.products|length)==1' '$RD/index.json' >/dev/null && [ -L '$H5/jarvis-data/reports/latest' ]"
check "feedback loop: planned task queued, feedback stored for the agent" "jq -e '.[0].status==\"queued\" and (.[0].task|test(\"alt text\"))' '$H5/.local/share/jarvis/server/queue/pdm.json' >/dev/null && grep -q 'Keep PRs small' '$H5/.local/share/jarvis/agents/pdm/feedback.md'"
echo ok > "$T/mode"
JARVIS_GITHUB_TOKEN=x S5 jarvis-server job queue pdm > "$T/queue.log" 2>&1
check "queue job runs the planned task, and the agent prompt carries the feedback" "jq -e '.[0].status==\"done\"' '$H5/.local/share/jarvis/server/queue/pdm.json' >/dev/null && grep -q 'Keep PRs small' \$(ls -t '$H5'/.local/share/jarvis/agents/pdm/runs/*.prompt.txt | head -1)"
check "spare-capacity step is off until the Hub is enabled" "S5 jarvis-server job spare 2>&1 | grep 'off' >/dev/null"

# scheduled product scripts: fresh checkout, only the named secret, no Claude; due weekly / after a deploy
check "PDM's pdm-docs refresh is weekly, needs no secret, and the scripts job offers a JARVIS_HANDOFF file" "jq -e '.agents.pdm.scripts[] | select(.name==\"pdm-docs\") | .every_days==7 and (.env|not)' '$H5/.config/jarvis/server.json' >/dev/null && grep -q 'JARVIS_HANDOFF' '$KIT/modules/server/home/.local/bin/jarvis-server'"
check "PDM's warm-up is configured as a weekly-only script (no after-deploy run) with only its CRON_SECRET" "jq -e '.agents.pdm.scripts[0] | .name==\"warm-ortho\" and .branch==\"master\" and .every_days==7 and (.after_deploy|not) and (.env|keys)==[\"CRON_SECRET\"]' '$H5/.config/jarvis/server.json' >/dev/null && jq -e '.agents.pdm.jobs | index(\"scripts\")' '$H5/.config/jarvis/server.json' >/dev/null"
check "the scripts timer is installed (hourly at :35)" "grep -q 'OnCalendar=\*-\*-\* \*:35:00 Europe/Lisbon' '$H5/.config/systemd/user/jarvis-scripts.timer' && grep -q 'jarvis-server job scripts' '$H5/.config/systemd/user/jarvis-scripts.service'"
cp "$H5/.config/jarvis/server.json" "$T/server.json.bak"
jq --arg run 'sh -c '"'"'echo "secret:${MY_SECRET:+set} gh:${JARVIS_GITHUB_TOKEN:+leak}${GH_TOKEN:+leak}${JARVIS_VERCEL_TOKEN:+leak} dir:$(basename "$PWD")" >> "$FAKE_DIR/script-run.log"; echo all good'"'"'' \
  '.agents.pdm.scripts = [{"name": "probe", "branch": "main", "run": $run, "every_days": 7, "env": {"MY_SECRET": "TEST_SCRIPT_SECRET"}}]' \
  "$T/server.json.bak" > "$H5/.config/jarvis/server.json"
S5out jarvis-server job scripts pdm > "$T/scripts0.log"
check "a script whose secret isn't set doesn't run (and says why)" "grep -q 'TEST_SCRIPT_SECRET is not set' '$T/scripts0.log' && [ ! -s '$T/script-run.log' ]"
echo 'TEST_SCRIPT_SECRET=scriptsecretvalue42' >> "$H5/.config/jarvis/secrets.env"
check "dry run: says the script would run (first run), names the secret, runs nothing" "S5out jarvis-server job scripts pdm --dry-run | grep 'would run (first run)' | grep -q MY_SECRET && [ ! -s '$T/script-run.log' ]"
n0=$(grep -c '^ARGS' "$T/claude-calls.log"); echo mine > "$R5/notes-in-progress.txt"
JARVIS_GITHUB_TOKEN=test-not-a-real-token JARVIS_VERCEL_TOKEN= S5out jarvis-server job scripts pdm > "$T/scripts1.log"
check "script ran in a fresh checkout with only its own secret (no GitHub/Vercel token), no Claude call" "grep -qx 'secret:set gh: dir:real-estate-explorer' '$T/script-run.log' && [ \$(grep -c '^ARGS' '$T/claude-calls.log') = $n0 ]"
check "run recorded (state, run log, audit), the checkout put back (branch + uncommitted file); the secret never in the summary" "jq -e '.\"pdm:probe\".rc == 0' '$H5/.local/state/jarvis/server/scripts.json' >/dev/null && tail -1 '$H5/.local/state/jarvis/server/runs.jsonl' | jq -e '.kind==\"scripts\" and .status==\"done\" and (.summary|test(\"all good\"))' >/dev/null && grep -q '\"event\":\"script-run\"' '$H5/.local/state/jarvis/audit.jsonl' && [ \"\$(git -C '$R5' branch --show-current)\" = main ] && [ \"\$(cat '$R5/notes-in-progress.txt')\" = mine ] && [ -z \"\$(git -C '$R5' stash list)\" ] && ! grep -rq scriptsecretvalue42 '$H5/.local/state/jarvis' '$H5/jarvis-data/share/server/scripts'"
S5out jarvis-server job scripts pdm > "$T/scripts2.log"
check "an hour later it isn't due again (weekly)" "grep -q 'probe: not due' '$T/scripts2.log' && [ \$(wc -l < '$T/script-run.log') = 1 ]"
cp "$T/server.json.bak" "$H5/.config/jarvis/server.json"; sed -i '/TEST_SCRIPT_SECRET/d' "$H5/.config/jarvis/secrets.env"
# backlog sync: a PR number written for another repo is looked up in that repo, not the section's
# (16 Nov 2026: "consultaelpgou PR #68" in the PDM section was ticked as real-estate-explorer #68, merged long before)
cp "$H5/.config/jarvis/backlog.json" "$T/backlog.json.bak" 2>/dev/null || true
cat > "$H5/.config/jarvis/backlog.json" <<'JSON'
{"sections": [{"match": "^## PDM", "agent": "pdm", "repo": "example/real-estate-explorer"}],
 "repos": {"pdm": "example/real-estate-explorer", "pgou": "example/consultaelpgou"}}
JSON
cat > "$T/pr-states.json" <<'JSON'
{"example/real-estate-explorer#12": {"state": "MERGED", "mergedAt": "2026-11-10T10:00:00Z"},
 "example/real-estate-explorer#13": {"state": "MERGED", "mergedAt": "2026-11-11T10:00:00Z"},
 "example/real-estate-explorer#68": {"state": "MERGED", "mergedAt": "2026-11-10T09:00:00Z"},
 "example/consultaelpgou#68": {"state": "OPEN", "mergedAt": null},
 "example/consultaelpgou#69": {"state": "MERGED", "mergedAt": "2026-11-12T10:00:00Z"},
 "example/consultaelpgou#70": {"state": "OPEN", "mergedAt": null}}
JSON
cat > "$T/backlog-test.md" <<'MD'
## PDM
- [~] A: section repo. PR #12 *Jarvis*
- [~] B: another repo by name. consultaelpgou PR #68 *Jarvis*
- [~] C: another repo by agent. PGOU PR #69 *Jarvis*
- [~] D: both. consultaelpgou#70 and PR #13 *Jarvis*
- [~] E: a repo the config doesn't know. other-kit PR #12 *Jarvis*
MD
echo "JARVIS_BACKLOG=\"$T/backlog-test.md\"" >> "$H5/.config/jarvis/kit.env"
S5out jarvis-backlog sync > "$T/backlog-sync.log"
check "backlog sync: plain PR #N is the section's repo (merged → [x] with the date)" "grep -qx -- '- \[x\] A: section repo. PR #12 \*Jarvis\* ✓ merged 2026-11-10' '$T/backlog-test.md'"
check "backlog sync: 'consultaelpgou PR #68' is that repo's #68 (open → stays [~]), not the section's merged #68" "grep -qx -- '- \[~\] B: another repo by name. consultaelpgou PR #68 \*Jarvis\*' '$T/backlog-test.md'"
check "backlog sync: an agent name ('PGOU PR #69') means that agent's repo" "grep -q -- '- \[x\] C: .* ✓ merged 2026-11-12' '$T/backlog-test.md'"
check "backlog sync: 'repo#N' and 'PR #N' on one line: one still open → [~]" "grep -q -- '- \[~\] D: both' '$T/backlog-test.md' && grep -q 'GH:pr view 70 -R example/consultaelpgou' '$T/gh-calls.log' && grep -q 'GH:pr view 13 -R example/real-estate-explorer' '$T/gh-calls.log'"
check "backlog sync: an unknown repo's 'other-kit PR #12' isn't taken for the section's (merged) #12" "grep -qx -- '- \[~\] E: a repo the config doesn.t know. other-kit PR #12 \*Jarvis\*' '$T/backlog-test.md'"
sed -i '/^JARVIS_BACKLOG=/d' "$H5/.config/jarvis/kit.env"
if [ -f "$T/backlog.json.bak" ]; then cp "$T/backlog.json.bak" "$H5/.config/jarvis/backlog.json"; else rm -f "$H5/.config/jarvis/backlog.json"; fi
S5 jarvis-status --write
check "status.json for the Hub (schema, agents, recent runs)" "jq -e '.schema==\"jarvis-status/1\" and (.agents.pdm.last|has(\"queue\")) and (.recent_runs|length) > 0' '$H5/jarvis-data/status.json' >/dev/null"
check "status page refuses to listen on every interface" "! JARVIS_STATUS_BIND=0.0.0.0:8787 S5 sh -c 'sed -i s/^JARVIS_STATUS_BIND=.*/JARVIS_STATUS_BIND=\\\"0.0.0.0:8787\\\"/ \"\$HOME/.config/jarvis/kit.env\"; timeout 3 jarvis-status serve' 2>/dev/null"
sed -i 's/^JARVIS_STATUS_BIND=.*/JARVIS_STATUS_BIND="127.0.0.1:8787"/' "$E"
S5 jarvis-server backup "$T/backups" > "$T/backup.log" 2>&1
bk=$(ls "$T"/backups/jarvis-data-*.tar.gz 2>/dev/null | head -1)
check "backup: one tarball of the data dir, no secrets, no worktrees" "[ -n '$bk' ] && tar -tzf '$bk' > '$T/bk.lst' && grep -q 'jarvis-data/share/agents/pdm/notes.md' '$T/bk.lst' && grep -q 'jarvis-data/reports/' '$T/bk.lst' && ! grep -q 'secrets.env' '$T/bk.lst' && ! grep -q '/worktrees/' '$T/bk.lst'"
S5 "$H5/.local/bin/jarvis-kit" doctor > "$T/server-doctor.log" 2>&1
check "doctor runs headless (no voice/keys checks)" "grep -q 'Server' '$T/server-doctor.log' && ! grep -q 'Kokoro model' '$T/server-doctor.log'"
