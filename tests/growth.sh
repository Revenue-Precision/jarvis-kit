#!/usr/bin/env bash
# tests/growth.sh — the growth loop (docs/sops/growth-loop.md): jarvis-growth's host guard, schedule, prompts and
# guardrails, the weekly post, the measurement shortcut, the product configs, the timer, and the docs that must agree.
# A throwaway HOME, a fake `claude` and a fake Hub file: nothing real is read, run or posted.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2
KIT=$PWD; G=$KIT/modules/work/home/.local/bin/jarvis-growth
. "$KIT/tests/lib.sh"
pass=0; failn=0
ok()  { echo "  PASS $*"; pass=$((pass+1)); }
bad() { echo "  FAIL $*"; failn=$((failn+1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME=$T/home JARVIS_GROWTH_CONF=$KIT/profiles/server/home/.config/jarvis/growth JARVIS_GROWTH_HUB_FAKE=$T/hub.json \
       JARVIS_WEEKEND=1 PYTHONDONTWRITEBYTECODE=1
mkdir -p "$HOME/.config/jarvis" "$T/bin"
for p in land-baseplate plotrender rp-contratos-na-hora emily; do mkdir -p "$HOME/Work/$p" && git -C "$HOME/Work/$p" init -q; done
# fake claude: records its args, stdin and PGOPTIONS; writes the weekly report file when the prompt names one
cat > "$T/bin/claude" <<'EOF'
#!/usr/bin/env bash
n=$(ls "$FAKE_DIR" 2>/dev/null | grep -c '^call')
{ printf '%s\n' "$@"; } > "$FAKE_DIR/call$n.args"; cat > "$FAKE_DIR/call$n.prompt"; echo "PGOPTIONS=$PGOPTIONS" > "$FAKE_DIR/call$n.env"
rf=$(grep -o 'Write the weekly report to [^ ]*\.md' "$FAKE_DIR/call$n.prompt" | sed 's/Write the weekly report to //')
[ -n "$rf" ] && echo "## Terrain this week (fake)" > "$rf"
echo "SPOKEN: fake run"; echo "---"; echo "report"
EOF
chmod +x "$T/bin/claude"; export PATH="$T/bin:$PATH" FAKE_DIR=$T/calls; mkdir -p "$FAKE_DIR"
calls() { ls "$FAKE_DIR" | grep -c '\.args$'; }

echo "== jarvis-growth basics"
check "python compiles" "python3 -m py_compile '$G' && rm -rf '$KIT/modules/work/home/.local/bin/__pycache__'"
check "--help prints the usage and starts nothing" "'$G' --help | grep -q 'growth loop' && [ \$(calls) = 0 ]"
check "every shipped product config is complete" "'$G' config > $T/config.txt; ! grep -q '✗ missing' $T/config.txt && grep -q 'terrain.*lanes pt, es, de, fr, lu, ie, us' $T/config.txt && [ \$(grep -c ': enabled, lanes' $T/config.txt) = 21 ]"
check "configs: terrain, plotrender, contratos and emily are on; the template is skipped" \
  "for p in terrain plotrender contratos emily; do grep -q \"^\$p (\$p.json): enabled\" $T/config.txt || exit 1; done; ! grep -q _template $T/config.txt"

echo "== host guard"
"$G" tick > "$T/tick.txt" 2>&1
check "not the host: a tick runs nothing and posts nothing" "[ \$(calls) = 0 ] && [ ! -s '$T/hub.json' ]"
echo '{"enabled": true, "merge_as": "fil"}' > "$HOME/.config/jarvis/release.json"
check "the release machine is the host by default" "'$G' status | grep -q 'host: yes (jarvis-release is on here'"
check "JARVIS_GROWTH_HOST=0 turns it off even there" "JARVIS_GROWTH_HOST=0 '$G' status | grep -q 'host: no'"
rm "$HOME/.config/jarvis/release.json"

echo "== a daily lane run"
JARVIS_GROWTH_HOST=1 "$G" run lane terrain pt > "$T/lane.txt" 2>&1
check "one Claude run for terrain/pt" "[ \$(calls) = 1 ] && ls '$HOME/.local/state/jarvis/growth/runs/' | grep -q 'lane-terrain-pt.md'"
P=$FAKE_DIR/call0.prompt; A=$FAKE_DIR/call0.args
check "it reads every admin tab and the funnel" "grep -q 'Read EVERY admin tab' '$P' && grep -q 'Journeys' '$P' && grep -q 'paywall_view' '$P'"
check "CRO first, ranked by traffic × conversion, with a metric per card" "grep -q 'CRO is the main concern' '$P' && grep -q 'traffic × conversion' '$P' && grep -q 'metric (the one deciding number' '$P'"
check "the guardrails are in the prompt" "grep -q 'never Vercel crons' '$P' && grep -q 'No pre-reading of zones with AI' '$P' && grep -q 'Never email, message or test on real customers' '$P' && grep -q 'A price, a plan, a paywall rule' '$P' && grep -q 'loop-legal checklist' '$P'"
check "database sessions are read-only" "grep -q 'PGOPTIONS=-c default_transaction_read_only=on' '$FAKE_DIR/call0.env'"
check "no repo edits or pushes are allowed (only notes and state)" "! grep -qx 'Edit' '$A' && ! grep -qx 'Write' '$A' && ! grep -q 'git push\\|gh pr create\\|apply_migration\\|execute_sql' '$A' && grep -q '^Write(.*growth' '$A'"
check "cards don't set not_before (it would hold the build)" "grep -q 'Leave not_before empty' '$P'"
check "the notes file was made for learnings" "[ -f '$HOME/.local/share/jarvis/growth/terrain/notes.md' ]"

echo "== measurement only starts Claude when a read date has come"
rm -f "$FAKE_DIR"/*; echo '{"answers": {"query_table": {"rows": []}}}' > "$T/hub.json"
JARVIS_GROWTH_HOST=1 "$G" tick > /dev/null 2>&1 &   # also runs lanes: count only measure calls
wait
check "nothing due → no measure run" "! grep -l 'measurement step' '$FAKE_DIR'/*.prompt >/dev/null 2>&1"
rm -f "$FAKE_DIR"/*; echo '{"answers": {"query_table": {"rows": [{"code": "T26-673", "title": "Read the title test", "not_before": "2000-01-01", "metric": "CTR"}]}}}' > "$T/hub.json"
JARVIS_GROWTH_HOST=1 "$G" run measure terrain > /dev/null 2>&1
check "a due card → one measure run that names it" "grep -l 'measurement step' '$FAKE_DIR'/*.prompt | xargs grep -q 'T26-673'"

echo "== weekly review posts to #development"
rm -f "$FAKE_DIR"/*; echo '{}' > "$T/hub.json"
JARVIS_GROWTH_HOST=1 "$G" run weekly terrain > /dev/null 2>&1
check "the weekly report is posted by the script" "python3 -c \"import json,sys; c=json.load(open('$T/hub.json'))['calls']; p=[x for x in c if x['tool']=='post_message']; sys.exit(0 if p and p[0]['args']['channel']=='development' and 'Terrain this week' in p[0]['args']['message'] else 1)\""
check "the weekly prompt owns the test log and promotes queued tests" "grep -q 'own this product.s A/B test log' '$FAKE_DIR/call0.prompt' && grep -q 'stage Bet' '$FAKE_DIR/call0.prompt'"

echo "== a product without its checkout is skipped and named once a week"
rm -rf "$HOME/Work/emily"; rm -f "$FAKE_DIR"/*; echo '{}' > "$T/hub.json"
mkdir -p "$HOME/.local/bin"; printf '#!/bin/sh\necho "$*" >> "$HOME/notified"\n' > "$HOME/.local/bin/jarvis-notify"; chmod +x "$HOME/.local/bin/jarvis-notify"
JARVIS_GROWTH_HOST=1 "$G" run followup emily > /dev/null 2>&1
JARVIS_GROWTH_HOST=1 "$G" run followup emily > /dev/null 2>&1
check "no run, one notice in Jarvis's notifications (not a Hub channel) with the clone command" "[ \$(calls) = 0 ] && [ \$(grep -c 'gh repo clone' \"\$HOME/notified\") = 1 ] && ! grep -q post_message '$T/hub.json'"

echo "== which days, and which projects"
cat > "$T/days.py" <<'PY'
import datetime as dt, importlib.machinery, importlib.util, json, os, sys
l = importlib.machinery.SourceFileLoader("g", sys.argv[1]); sp = importlib.util.spec_from_loader("g", l); g = importlib.util.module_from_spec(sp); sys.argv = ["x"]; l.exec_module(g)
mon, tue = dt.datetime(2026, 12, 28), dt.datetime(2026, 12, 29)
ps = {p["product"]: p for p in g.products()}
assert not {"vyve", "argus", "digicampo"} & set(ps), "paused and retired ones are off"
assert g.products(all_=True) and any(p["product"] == "vyve" and p["_off"] for p in g.products(all_=True))
assert g.on_day(ps["atilia"], mon) and not g.on_day(ps["atilia"], tue) and g.on_day(ps["terrain"], tue)
t = {x["key"]: x for x in ps["terrain"]["lanes"]}
assert g.on_day(t["lu"], tue) and not g.on_day(t["us"], tue) and g.on_day(t["pt"], mon) and g.on_day(t["pt"], tue)
assert g.problems({**ps["atilia"], "days": [9]}) and g.problems({**ps["atilia"], "steps": ["nope"]})
r = g.rules(ps["warren"]); assert "Don't guess them" in r and len(g.better()["rules"]["approvers"]) == 2 and all(n in r for n in g.better()["rules"]["approvers"]) and "loop-legal" in r
os.environ["JARVIS_BETTER_CONF"] = "/dev/null"; assert "assigned to" in g.rules(ps["warren"]) and "anything legal" in g.rules(ps["warren"]), "without a team's rules, as before"
run = lambda res, lane="all", step="lane": {"step": step, "product": "atilia", "lane": lane, "result": res}
assert g.owed({"runs": [run("ok"), run("skipped")]}, "lane", "atilia", "all"), "stopped by the usage limit: due again"
assert not g.owed({"runs": [run("skipped"), run("ok")]}, "lane", "atilia", "all") and not g.owed({}, "lane", "atilia", "all")
print("fine")
PY
check "a product or a lane with days runs only then, and a paused or retired project never" "[ \"\$(python3 $T/days.py '$G' 2>&1 | tail -1)\" = fine ]"

echo "== timer, install and docs"
U=$KIT/modules/work/home/.config/systemd/user
check "timer weekdays 06:30, service runs the tick" "grep -q 'OnCalendar=Mon..Fri 06:30' '$U/jarvis-growth.timer' && grep -q 'jarvis-growth tick' '$U/jarvis-growth.service'"
check "the timer is switched on by jarvis-kit update (UNITS_ENABLE)" "grep -q '^UNITS_ENABLE=.*jarvis-growth.timer' '$KIT/modules/work/module.conf'"
check "launchd turns the timer into 5 weekday entries" "[ \$(python3 '$KIT/modules/mac/home/.local/share/jarvis/mac/launchd.py' calendar 'Mon..Fri 06:30' | grep -o Weekday | wc -l) = 5 ]"
S=$KIT/docs/sops/growth-loop.md
check "the SOP has the process, test log, guardrails, weekly report and How to add a product" \
  "grep -q '^## 1. The loop' '$S' && grep -q '^## 4. A/B tests and the test log' '$S' && grep -q '^## 6. Guardrails' '$S' && grep -q '^## 7. Weekly report' '$S' && grep -q '^## 9. How to add a product' '$S'"
check "the experiments skill has frontmatter and the log format" "head -3 '$KIT/modules/loop/skills/loop-experiments/SKILL.md' | grep -q '^name: loop-experiments' && grep -q 'Deciding metric' '$KIT/modules/loop/skills/loop-experiments/SKILL.md'"
check "the launch checklist names the growth loop standard" "grep -q 'growth-loop.md' '$KIT/docs/sops/launch-checklist.md'"
B=$(dirname "$KIT")/briefs/launch-checklist.md
if [ -f "$B" ]; then check "the two launch checklists are identical" "cmp -s '$KIT/docs/sops/launch-checklist.md' '$B'"; fi
check "the team lane profile (alex.json) builds terrain and plotrender" "python3 -c \"import json,sys; p=json.load(open('$KIT/profiles/server/home/.config/jarvis/loop-lanes/alex.json'))['products']; sys.exit(0 if {'terrain','plotrender'} <= set(p) else 1)\""

echo "growth: $pass passed, $failn failed"
[ "$failn" = 0 ]
