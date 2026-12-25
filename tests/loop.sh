# shellcheck shell=bash
# tests/loop.sh — sourced by tests/run.sh: backlog dated items, autopilot fair share, the Ops watchdog.
# Throwaway HOMEs only; a local HTTP server stands in for the sites; no Hub, no network.
L=$T/loop; LH=$L/home; mkdir -p "$LH/.config/jarvis" "$LH/.local/bin" "$LH/.local/state/jarvis" "$LH/Work"
W=modules/work/home/.local/bin

# --- jarvis-backlog: section → agent mapping and dated items
cat > "$LH/.config/jarvis/backlog.json" <<'EOF'
{"me": "Kim", "sections": [{"match": "^Shop", "agent": "shop"}, {"match": "^The Hub\\b", "agent": "hub"}]}
EOF
NEXT=$(date -d '+20 days' '+%-d %b'); PAST=$(date -d '-3 days' '+%-d %b')
cat > "$LH/Work/BACKLOG.md" <<EOF
## Shop (\`shop\`)
- [ ] Fix the cart button. *Jarvis*
- [ ] Re-check the title test on ~$NEXT in Search Console. *Jarvis*
- [ ] Compare the variant pages on **$PAST**. *Jarvis*
- [ ] A week after #12 is live: group the INP events. *Jarvis*
- [ ] Ship the redesign by $NEXT. *Jarvis*
- [ ] Decide the price. *Kim*
## The Hub (\`hub\`)
- [ ] Hub item. *Jarvis*
## Supabase storage (Hub & POCs)
- [ ] Not an agent's. *Jarvis*
EOF
BL=$L/items.json; HOME=$LH python3 "$W/jarvis-backlog" list --json > "$BL"
due() { python3 -c 'import json,sys; its=json.load(open(sys.argv[1])); print(" ".join(str(i["due"]).lower() for i in its))' "$BL"; }
check "backlog: sections map to agents (anchored, Hub section only)" "python3 -c 'import json,sys; a=[i[\"agent\"] for i in json.load(open(sys.argv[1]))]; sys.exit(a!=[\"shop\"]*6+[\"hub\",None])' '$BL'"
check "backlog: dated items wait; past dates and deadlines don't" "[ \"\$(due)\" = 'true false true false true false true false' ]"
check "backlog: notBefore is the future date" "python3 -c 'import json,sys,datetime as d; i=json.load(open(sys.argv[1]))[1]; sys.exit(i[\"notBefore\"]!=(d.date.today()+d.timedelta(days=20)).isoformat())' '$BL'"
check "backlog: list shows why an item waits" "HOME='$LH' python3 '$W/jarvis-backlog' list | grep -q 'not before' && HOME='$LH' python3 '$W/jarvis-backlog' list | grep -q '\\[waiting\\]'"

# --- jarvis-autopilot: fair share across agents, cap per agent per day, dated items skipped
cp "$W/jarvis-autopilot" "$LH/.local/bin/"
cat > "$LH/.local/bin/jarvis-backlog" <<'EOF'
#!/usr/bin/env python3
import json, os, sys
H = os.path.expanduser("~")
if sys.argv[1] == "list":
    its = [{"id": f"a{i}", "agent": "a", "title": f"a{i}", "text": "", "startable": True, "due": True} for i in range(6)]
    its += [{"id": "b0", "agent": "b", "title": "b0", "text": "", "startable": True, "due": True},
            {"id": "b1", "agent": "b", "title": "b1", "text": "", "startable": True, "due": False, "notBefore": "2099-01-01"},
            {"id": "c0", "agent": "c", "title": "c0", "text": "", "startable": True, "due": True}]
    print(json.dumps(its))
elif sys.argv[1] == "start":
    open(f"{H}/started", "a").write(sys.argv[2] + "\n")
EOF
printf '#!/bin/sh\nexit 0\n' > "$LH/.local/bin/jarvis-log"; chmod +x "$LH/.local/bin/"*
mkdir -p "$LH/.local/share/jarvis/agents/"{a,b,c}
echo '{"enabled": true, "agents": ["a", "b", "c"], "hours": [0, 24], "maxRunsPerDay": 10, "maxPerAgentPerDay": 2, "retryAfterHours": 24, "skip": []}' > "$LH/.config/jarvis/autopilot.json"
for _ in 1 2 3 4; do HOME=$LH JARVIS_WEEKEND=1 python3 "$LH/.local/bin/jarvis-autopilot"; done
check "autopilot: every agent gets a turn, a capped at 2 a day, b's dated item skipped" "[ \"\$(tr '\n' ' ' < '$LH/started')\" = 'a0 b0 c0 a1 ' ]"
check "autopilot status shows runs per agent" "HOME='$LH' python3 '$LH/.local/bin/jarvis-autopilot' status | grep -q 'a 2 · b 1 · c 1'"

# --- jarvis-watchdog
check "watchdog does nothing without its config" "HOME='$LH' python3 '$W/jarvis-watchdog' 2>&1 | grep -q 'nothing to do'"
mkdir -p "$L/www/api"; echo '{"setup": {"payments": false}}' > "$L/www/api/status"; echo hi > "$L/www/index.html"
PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$L/www" >/dev/null 2>&1 & WPID=$!
for _ in $(seq 50); do curl -s -o /dev/null "http://127.0.0.1:$PORT/" && break; sleep 0.1; done
cat > "$LH/.config/jarvis/watchdog.json" <<EOF
{"hub_server": "", "default_owner": "Kim", "checks": [
  {"key": "site", "kind": "http", "url": "http://127.0.0.1:$PORT/", "critical": true},
  {"key": "pay", "kind": "json_flag", "label": "payments on", "url": "http://127.0.0.1:$PORT/api/status", "path": "setup.payments", "critical": true},
  {"key": "flag-missing", "kind": "json_flag", "url": "http://127.0.0.1:$PORT/api/status", "path": "setup.nope"},
  {"key": "gpu", "kind": "ollama_gpu", "url": ""}]}
EOF
printf '#!/bin/sh\necho "$*" >> "$HOME/notified"\n' > "$LH/.local/bin/jarvis-notify"; chmod +x "$LH/.local/bin/jarvis-notify"
out=$(HOME=$LH JARVIS_WEEKEND=1 python3 "$W/jarvis-watchdog" --dry)
check "watchdog --dry: ok / FAIL / skip, nothing written" "grep -q '^ok  *site' <<<\"\$out\" && grep -q '^FAIL  *pay' <<<\"\$out\" && grep -q '^skip  *flag-missing' <<<\"\$out\" && grep -q '^skip  *gpu' <<<\"\$out\" && [ ! -e '$LH/notified' ] && [ ! -e '$LH/.local/state/jarvis/watchdog.json' ]"
HOME=$LH JARVIS_WEEKEND=1 python3 "$W/jarvis-watchdog" --critical >/dev/null; HOME=$LH JARVIS_WEEKEND=1 python3 "$W/jarvis-watchdog" --critical >/dev/null
check "watchdog: a failure notifies once, not every run" "[ \"\$(grep -c 'payments on' '$LH/notified')\" = 1 ] && grep -q '\"pay\"' '$LH/.local/state/jarvis/watchdog.json'"
echo '{"setup": {"payments": true}}' > "$L/www/api/status"
HOME=$LH JARVIS_WEEKEND=1 python3 "$W/jarvis-watchdog" >/dev/null
check "watchdog: recovery notifies and clears it" "grep -q 'recovered' '$LH/notified' && HOME='$LH' python3 '$W/jarvis-watchdog' status | grep -q 'nothing failing'"
kill "$WPID" 2>/dev/null
check "watchdog: never prints secrets" "python3 -c '
import sys; src=open(sys.argv[1]).read().split(\"\\ndef get(\")[0]; ns={}; exec(src, ns)
s=ns[\"scrub\"](\"FAILED: CRON_SECRET=abc123def456 Bearer xyz \" + \"sk\" + \"_live_ABCDEFGH123 token gh\" + \"p_abcdefghijklmnop12\")
sys.exit(any(x in s for x in (\"abc123\", \"xyz\", \"ABCDEFGH\", \"ghp_abc\")))' '$W/jarvis-watchdog'"
check "watchdog: RP config is valid JSON with stable unique keys" "python3 -c 'import json,sys; k=[c[\"key\"] for c in json.load(open(sys.argv[1]))[\"checks\"]]; sys.exit(len(k)!=len(set(k)))' profiles/server/home/.config/jarvis/watchdog.json"
HOME=$LH python3 "$W/jarvis-watchdog" adopt pay T26-1 >/dev/null; HOME=$LH python3 "$W/jarvis-watchdog" adopt site T26-1 >/dev/null
check "watchdog adopt: existing Hub tasks are tracked, one task for several keys" "HOME='$LH' python3 '$W/jarvis-watchdog' status | grep -c 'task T26-1' | grep -qx 2"

# --- jarvis-loop: the dispatcher end to end on a fake Hub (file), fake gh, fake agent and fake reviewer
R=$L/loop; RH=$R/home; RB=$RH/.local/bin; mkdir -p "$RB" "$RH/.config/jarvis" "$R/fakebin" "$R/www/loop-t26-1-fix-the-cart-button"
cp "$W/jarvis-loop" "$W/jarvis-loop-check" "$W/jarvis-backlog" "$RB/"; cp modules/core/home/.local/bin/jarvis-human "$RB/"
printf '#!/bin/sh\nexit 0\n' > "$RB/jarvis-log"; printf '#!/bin/sh\necho "$*" >> "$HOME/notified"\n' > "$RB/jarvis-notify"
echo '{"plans": {"month": 1}}' > "$R/www/loop-t26-1-fix-the-cart-button/status.json"; echo ok > "$R/www/loop-t26-1-fix-the-cart-button/index.html"
# fake agent: records what it was given, opens "PR #7", leaves a human step for the reviewer
cat > "$RB/jarvis-agent" <<'EOF'
#!/bin/sh
printf '%s\n---\nturns=%s settings=%s model=%s nodb=%s\n' "$3" "$JARVIS_MAX_TURNS" "$JARVIS_AGENT_SETTINGS" "$JARVIS_AGENT_MODEL" "$JARVIS_NO_DB_WRITES" >> "$HOME/agent-tasks"
printf 'SPOKEN: Fixed the cart button.\n---\nPR: https://github.com/org/shop/pull/7\n\n## For Kim\n- Approve the new button copy\n' > "$JARVIS_RESULT_FILE"
echo '{"num_turns": 12, "subtype": "success"}' > "$JARVIS_RESULT_FILE.json"; echo 0 > "$JARVIS_RESULT_FILE.rc"
EOF
# fake reviewer: blocks the first time (one real blocker, one without evidence), passes after
cat > "$RB/jarvis-claude" <<'EOF'
#!/bin/sh
cat > /dev/null; n=$(cat "$HOME/reviews" 2>/dev/null || echo 0); echo $((n+1)) > "$HOME/reviews"
if [ "$n" = 0 ]; then
  printf '```json\n{"verdict":"block","blockers":[{"file":"app.ts","line":3,"quote":"const total = price * qty","trigger":"qty 0","breaks":"free orders"},{"file":"nope.ts","line":1,"quote":"zzz","trigger":"t","breaks":"made up"}],"notes":[],"summary":"Fixes the button."}\n```\n'
else printf '```json\n{"verdict":"pass","blockers":[],"notes":["name the constant"],"summary":"Fixes the cart button."}\n```\n'; fi
EOF
cat > "$R/fakebin/gh" <<'EOF'
#!/bin/sh
case "$1 $2" in
  "pr view") printf '{"number":7,"url":"https://github.com/org/shop/pull/7","title":"Fix the cart button","body":"Hub: T26-1","state":"%s","headRefName":"loop/t26-1-fix-the-cart-button","headRefOid":"sha-%s","baseRefName":"dev","mergeCommit":{"oid":"m1"},"mergedAt":"2026-12-02T10:00:00Z","files":[{"path":"app.ts","additions":3,"deletions":1}]}\n' "$(cat "$HOME/pr-state")" "$(cat "$HOME/reviews" 2>/dev/null || echo 0)" ;;
  "pr diff") printf 'diff --git a/app.ts b/app.ts\n--- a/app.ts\n+++ b/app.ts\n@@ -1,3 +1,3 @@\n+const total = price * qty\n' ;;
  "pr list") echo '[]' ;;
  api*) case "$2" in *compare*) echo '{"status":"behind"}' ;; *) echo '[]' ;; esac ;;
esac
EOF
chmod +x "$RB"/* "$R/fakebin/gh"; echo OPEN > "$RH/pr-state"
PORT2=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')
python3 -m http.server "$PORT2" --bind 127.0.0.1 --directory "$R/www" >/dev/null 2>&1 & WPID2=$!
for _ in $(seq 50); do curl -s -o /dev/null "http://127.0.0.1:$PORT2/" && break; sleep 0.1; done
cat > "$RH/.config/jarvis/loop.json" <<EOF
{"enabled": true, "lane": "kim", "me": "Kim", "hours": [0, 24], "weekends": true, "max_attempts": 2,
 "products": {"shop": {"agent": "shop", "repo": "org/shop", "base": "dev", "reviewer": "Kim", "owner": "Robin",
   "preview": {"url_template": "http://127.0.0.1:$PORT2/{branch}", "paths": [{"path": "/", "expect": 200}, {"path": "/status.json", "json": "plans"}], "required": true}}}}
EOF
FUT=$(date -d '+5 days' +%F)
cat > "$R/hub.json" <<EOF
{"tasks": [
 {"id": "t1", "code": "T26-1", "title": "Fix the cart button", "product": "shop", "stage": "Approved", "status": "sprint", "priority": "medium", "blocked": false, "loop_attempts": 0, "description": "The cart button does nothing on phones."},
 {"id": "t2", "code": "T26-2", "title": "Later", "product": "shop", "stage": "Approved", "status": "sprint", "priority": "high", "not_before": "$FUT", "blocked": false, "loop_attempts": 0},
 {"id": "t3", "code": "T26-3", "title": "Stuck", "product": "shop", "stage": "Approved", "status": "sprint", "priority": "high", "blocked": true, "loop_attempts": 2},
 {"id": "t4", "code": "T26-4", "title": "Other product", "product": "else", "stage": "Approved", "status": "sprint", "blocked": false}],
 "comments": []}
EOF
lt() {   # one tick, then wait for the (fake) build it started
  HOME=$RH PATH="$R/fakebin:$PATH" JARVIS_LOOP_HUB_FAKE=$R/hub.json python3 "$RB/jarvis-loop" tick >> "$R/ticks.log" 2>&1
  for _ in $(seq 50); do ls "$RH/.local/state/jarvis/loop/runs/"*.md 2>/dev/null | while read -r f; do [ -e "$f.rc" ] || echo x; done | grep -q x || break; sleep 0.1; done
}
card() { python3 -c 'import json,sys; t=[t for t in json.load(open(sys.argv[1]))["tasks"] if t["code"]==sys.argv[2]][0]; print(t.get(sys.argv[3]))' "$R/hub.json" "$1" "$2"; }
lt
check "loop: claims the due card and starts a build (Opus, turn cap, Stop hook, database not shut off)" "[ \"\$(card T26-1 stage)\" = Building ] && [ \"\$(card T26-1 claimed_by)\" = loop:kim ] && grep -q 'turns=80 settings=.*stop-hook.json model=claude-opus-5-6 nodb=$' '$RH/agent-tasks'"
check "loop: leaves not_before, blocked and other products' cards alone" "[ \"\$(card T26-2 stage)\" = Approved ] && [ \"\$(card T26-2 claimed_by)\" = None ] && [ \"\$(card T26-3 claimed_by)\" = None ] && [ \"\$(card T26-4 claimed_by)\" = None ]"
lt
check "loop: PR found, human steps posted (jarvis-human's parser), review blocked on evidence, back to Build" "[ \"\$(card T26-1 pr_url)\" = https://github.com/org/shop/pull/7 ] && grep -q 'Approve the new button copy' '$R/hub.json' && [ \"\$(card T26-1 loop_attempts)\" = 1 ] && grep -q 'app.ts:3' '$R/hub.json'"
check "loop: a blocker without evidence is only a note" "grep -q 'unverified, not blocking' '$R/hub.json'"
lt
check "loop: the rebuild gets the blockers to fix" "grep -c 'app.ts:3' '$RH/agent-tasks' | grep -qx 1"
lt
check "loop: review passes and the preview answers → PR review, assigned to the reviewer" "[ \"\$(card T26-1 stage)\" = 'PR review' ] && [ \"\$(card T26-1 assigned_to)\" = Kim ] && grep -q 'Ready for review' '$R/hub.json' && grep -q '$PORT2/loop-t26-1-fix-the-cart-button' '$R/hub.json'"
echo MERGED > "$RH/pr-state"; lt
check "loop: merged into dev → Releasing" "[ \"\$(card T26-1 stage)\" = Releasing ]"
lt
check "loop: on main → Done, claim released" "[ \"\$(card T26-1 stage)\" = Done ] && [ \"\$(card T26-1 status)\" = done ] && [ \"\$(card T26-1 claimed_by)\" = None ]"
kill "$WPID2" 2>/dev/null
check "loop: --dry writes nothing" "cp '$R/hub.json' '$R/before.json'; python3 - '$R/hub.json' <<'PY'
import json,sys; d=json.load(open(sys.argv[1])); d['tasks'][0].update(stage='Approved', claimed_by=None); json.dump(d,open(sys.argv[1],'w'))
PY
cp '$R/hub.json' '$R/before.json'; HOME='$RH' PATH='$R/fakebin:$PATH' JARVIS_LOOP_HUB_FAKE='$R/hub.json' python3 '$RB/jarvis-loop' tick --dry | grep -q 'would start' && cmp -s '$R/hub.json' '$R/before.json'"
check "loop: launchd plist for the Mac mini parses (keeps builds alive)" "HOME='$RH' python3 '$RB/jarvis-loop' launchd | python3 -c 'import plistlib,sys; p=plistlib.loads(sys.stdin.buffer.read()); sys.exit(not (p[\"StartInterval\"]==600 and p[\"AbandonProcessGroup\"] and p[\"Label\"]==\"com.jarvis.loop.kim\"))'"
check "loop: nothing configured → does nothing" "HOME='$LH' python3 '$RB/jarvis-loop' 2>&1 | grep -q 'nothing to do'"

# --- jarvis-loop: logs, status, pause, budgets, timeouts, guard, and the whole loop simulated
check "loop log: one line per step, filterable by card" "HOME='$RH' python3 '$RB/jarvis-loop' log 100 T26-1 | grep -q 'build_started' && HOME='$RH' python3 '$RB/jarvis-loop' log --json | python3 -c 'import json,sys; e=json.load(sys.stdin); sys.exit(not {\"claimed\",\"build_started\",\"build_finished\",\"review_done\",\"sent_back\",\"stage\"} <= {x[\"event\"] for x in e})'"
check "loop status --json: lane, budgets, cards by stage (for Jarvis Chat)" "HOME='$RH' PATH='$R/fakebin:$PATH' JARVIS_LOOP_HUB_FAKE='$R/hub.json' python3 '$RB/jarvis-loop' status --json | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(not (d[\"lane\"]==\"loop:kim\" and d[\"budget\"][\"builds\"][0]>=2 and \"stages\" in d[\"products\"][\"shop\"]))' && [ -s '$RH/.local/state/jarvis/loop/status.json' ]"
python3 - "$R/hub.json" <<'PY'
import json,sys; d=json.load(open(sys.argv[1])); t=d['tasks'][0]; t.update(stage='Approved', status='sprint', claimed_by=None, blocked=False); json.dump(d,open(sys.argv[1],'w'))
PY
HOME=$RH python3 "$RB/jarvis-loop" pause "testing" >/dev/null
lt
check "loop pause: nothing new starts, and status says why" "[ \"\$(card T26-1 stage)\" = Approved ] && HOME='$RH' PATH='$R/fakebin:$PATH' JARVIS_LOOP_HUB_FAKE='$R/hub.json' python3 '$RB/jarvis-loop' status | grep -q 'paused: testing'"
HOME=$RH python3 "$RB/jarvis-loop" resume >/dev/null
python3 - "$RH/.config/jarvis/loop.json" <<'PY'
import json,sys; c=json.load(open(sys.argv[1])); c['budget']={'builds_per_day': 0}; json.dump(c,open(sys.argv[1],'w'))
PY
lt
check "loop budget: no builds once the day's budget is used" "[ \"\$(card T26-1 stage)\" = Approved ] && grep -q 'build budget for today used up' '$R/ticks.log'"
python3 - "$RH/.config/jarvis/loop.json" <<'PY'
import json,sys; c=json.load(open(sys.argv[1])); c.pop('budget'); c['build_timeout_min']=1; json.dump(c,open(sys.argv[1],'w'))
PY
# a build that hangs: the lane stops it after build_timeout_min and counts it as an attempt
setsid sleep 300 & SLP=$!
python3 - "$R/hub.json" "$RH/.local/state/jarvis/loop/state.json" "$SLP" <<'PY'
import json,sys,time; d=json.load(open(sys.argv[1])); t=d['tasks'][0]; t.update(stage='Building', status='in_progress', claimed_by='loop:kim', loop_attempts=0); json.dump(d,open(sys.argv[1],'w'))
st=json.load(open(sys.argv[2])); st['runs']['T26-1']={'pid': int(sys.argv[3]), 'result': '/nonexistent/x.md', 'started': 'then', 'started_ts': time.time()-600, 'branch': 'loop/x'}; json.dump(st,open(sys.argv[2],'w'))
PY
lt; sleep 0.3
check "loop timeout: a hung build is stopped and sent back as an attempt" "! kill -0 $SLP 2>/dev/null && [ \"\$(card T26-1 loop_attempts)\" = 1 ] && grep -q 'ran over 1 minutes' '$R/hub.json'"
kill $SLP 2>/dev/null
check "loop guard: a key in the diff is a blocker with file and line, and the key is never repeated" "python3 - '$RB/jarvis-loop' <<'PY'
import sys, importlib.machinery, importlib.util
l = importlib.machinery.SourceFileLoader('jl', sys.argv[1]); m = importlib.util.module_from_spec(importlib.util.spec_from_loader('jl', l)); l.exec_module(m)
key = 'sk' + '_live_' + 'A1b2C3d4E5f6G7h8'
diff = 'diff --git a/x b/x\n--- a/x\n+++ b/lib/pay.ts\n@@ -1,1 +1,2 @@\n ctx\n+const k = \"' + key + '\"\n+++ b/supabase/migrations/0042_x.sql\n@@ -0,0 +1 @@\n+alter table t add c int;\n'
b, flags, mig = m.guard({}, {}, diff)
assert len(b) == 1 and b[0]['file'] == 'lib/pay.ts' and b[0]['line'] == 2, b
assert key not in repr(b) and key not in repr(flags), 'leaked'
assert mig == ['supabase/migrations/0042_x.sql'] and any('protected' in f for f in flags), (mig, flags)
PY"
check "loop simulate: every scenario ends where it should, and the run keeps its promises (no key past the guard, reviewer without tools)" "(cd / && HOME='$RH' python3 '$RB/jarvis-loop' simulate --json) > '$R/sim.json' && python3 - '$R/sim.json' <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d['ok'] and len(d['checks']) >= 11 and all(d['checks'].values()), [k for k, v in d['checks'].items() if not v]
assert 'SIMULATEDKEY' not in json.dumps(d)
PY"

# --- jarvis-loop-check: the Stop hook
G=$R/repo; mkdir -p "$G"; git -C "$G" init -q -b dev; git -C "$G" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
git -C "$G" update-ref refs/remotes/origin/dev HEAD
echo '{"scripts": {"lint": "exit 1", "test": "echo ok"}}' > "$G/package.json"
hk() { echo '{"session_id": "s1", "cwd": "'"$G"'"}' | HOME=$RH python3 "$RB/jarvis-loop-check" 2>"$R/hook.err"; echo $?; }
check "stop hook: failing lint blocks stopping (exit 2, output for Claude)" "[ \"\$(hk)\" = 2 ] && grep -q 'npm run -s lint' '$R/hook.err'"
hk >/dev/null; hk >/dev/null
check "stop hook: gives up after 3 blocks" "[ \"\$(hk)\" = 0 ] && grep -q 'letting you stop' '$R/hook.err'"
echo '{"scripts": {"lint": "true"}}' > "$G/package.json"
check "stop hook: passing checks let it stop; .jarvis/checks overrides" "[ \"\$(hk)\" = 0 ] && mkdir -p '$G/.jarvis' && echo 'false' > '$G/.jarvis/checks' && [ \"\$(echo '{\"session_id\": \"s2\", \"cwd\": \"$G\"}' | HOME='$RH' python3 '$RB/jarvis-loop-check' 2>/dev/null; echo \$?)\" = 2 ]"

# --- jarvis-backlog export --hub
mkdir -p "$RH/Work"; cat > "$RH/Work/BACKLOG.md" <<'EOF'
## Shop (`shop`)
- [ ] Fix the checkout total when the quantity is zero. *Jarvis*
- [~] Make the sample button visible on phones, PR #9. *Jarvis*
- [x] Done already. *Jarvis*
- [ ] Re-check the title test on ~1 Jan. *Jarvis*
## Notes
- [ ] Not a product item. *Jarvis*
EOF
echo '{"sections": [{"match": "^Shop", "agent": "shop", "repo": "org/shop"}], "repos": {"shop": "org/shop"}}' > "$RH/.config/jarvis/backlog.json"
echo '{"tasks": [], "comments": []}' > "$R/hub2.json"
ex() { HOME=$RH JARVIS_LOOP_HUB_FAKE=$R/hub2.json python3 "$RB/jarvis-backlog" export --hub --product shop "$@"; }
check "export --dry: lists the cards, writes nothing" "ex --dry | grep -q 'would create 3 card' && grep -q '\"tasks\": \\[\\]' '$R/hub2.json'"
ex >/dev/null
check "export: Idea cards with product, source_key, not_before, reviewer; [~] with its PR → PR review" "python3 -c '
import json,sys; t=json.load(open(sys.argv[1]))[\"tasks\"]; by={x[\"source_key\"].split(\":\")[0]:x for x in t}
assert len(t)==3, t
pr=[x for x in t if x[\"stage\"]==\"PR review\"][0]; assert pr[\"pr_url\"]==\"https://github.com/org/shop/pull/9\", pr
nb=[x for x in t if x.get(\"not_before\")][0]; assert nb[\"stage\"]==\"Idea\" and nb[\"not_before\"].endswith(\"-01-01\"), nb
assert all(x[\"product\"]==\"shop\" and x[\"reviewer\"]==\"Kim\" for x in t)' '$R/hub2.json'"
check "export: re-running creates nothing new" "ex | grep -q 'created 0 card(s), 3 already'"

# --- jarvis-loop: hardening (unit checks on the dispatcher's own functions)
check "loop units: pid identity, secrets, guard, verdicts, previews, config defaults, hours, Hub answers" "HOME='$RH' python3 - '$RB/jarvis-loop' <<'PY'
import os, sys, subprocess, importlib.machinery, importlib.util, json
l = importlib.machinery.SourceFileLoader('jl', sys.argv[1]); m = importlib.util.module_from_spec(importlib.util.spec_from_loader('jl', l)); l.exec_module(m)
p = subprocess.Popen(['sleep', '30'], start_new_session=True)
assert m.alive({'pid': p.pid, 'lstart': m.proc_start(p.pid)}), 'own build alive'
assert not m.alive({'pid': p.pid, 'lstart': 'Thu Jan  1 00:00:00 1970'}), 'a reused pid is not our build'
m.stop_group({'pid': p.pid, 'lstart': m.proc_start(p.pid)}, grace=2); p.wait(timeout=5)
s = m.scrub('ANTHROPIC_API_KEY=abc123xyz sk-ant-' + 'a' * 30 + ' token npm_' + 'b' * 36)
assert 'abc123xyz' not in s and 'aaaa' not in s and 'bbbb' not in s, s
d = 'diff --git a/.github/workflows/ci.yml b/.github/workflows/ci.yml\n--- a/.github/workflows/ci.yml\n+++ /dev/null\n@@ -1 +0,0 @@\n-on: push\n' \
    'diff --git a/package.json b/package.json\n--- a/package.json\n+++ b/package.json\n@@ -1,1 +1,1 @@\n-  \"lint\": \"eslint .\",\n+  \"lint\": \"true\",\n'
b, flags, mig = m.guard({}, {'protected': ['docs/*']}, d)
assert any('.github/workflows/ci.yml' in f for f in flags), flags            # a deleted protected file is flagged
assert any('check scripts' in f and 'lint' in f for f in flags), flags        # weakening the checks is flagged
diff = 'diff --git a/a.ts b/a.ts\n--- a/a.ts\n+++ b/a.ts\n@@ -1,2 +1,3 @@\n+const a = 1\n+const b = a / 0\n'
good, notes = m.validate({'blockers': [{'file': 'a.ts', 'line': 2, 'quote': '+const a = 1\n+const b = a / 0', 'trigger': 't', 'breaks': 'b'}]}, diff)
assert len(good) == 1, (good, notes)                                          # a quote over two lines still counts
assert m.preview_host_ok('https://shop-git-x-team.vercel.app', {}) and not m.preview_host_ok('http://shop.vercel.app', {})
assert not m.preview_host_ok('https://evil.example.com', {'url_template': 'https://shop-git-{branch}-team.vercel.app'})
assert m.same_person('Kim Lee', 'kim.lee@example.com') and not m.same_person('Ki', 'Kim')
cfg, probs, warns = m.effective_config({'lane': 'kim', 'products': {'shop': {'repo': 'org/shop', 'reviewr': 'x'}}})
pr = cfg['products']['shop']
assert pr['agent'] == 'shop' and pr['base'] == 'dev' and pr['reviewer'] == 'Kim' and pr['owner'] == 'Kim', pr
assert not probs and any('reviewr' in w for w in warns), (probs, warns)
assert m.effective_config({'lane': 'Bad Lane/..', 'products': {}})[1], 'a lane that would name files badly'
os.environ.pop('JARVIS_WEEKEND', None); os.environ['JARVIS_LOOP_NOW'] = '2026-12-02T23:30'; lp = m.Loop.__new__(m.Loop); lp.cfg = {'hours': [22, 6]}
assert m.Loop.not_now_here(lp) == '', 'hours across midnight'
lp.cfg = {'hours': [8, 20]}; assert 'outside hours' in m.Loop.not_now_here(lp)
os.environ['JARVIS_LOOP_NOW'] = '2026-12-05T10:00'; assert 'weekend' in m.Loop.not_now_here(lp)
del os.environ['JARVIS_LOOP_NOW']
raw = 'event: message\ndata: {\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"content\":[{\"text\":\"ok\"}]}}\n\ndata: {\"jsonrpc\":\"2.0\",\"method\":\"notifications/progress\"}\n'
assert m.rpc_answer(raw)['result']['content'][0]['text'] == 'ok'
assert m.Loop.settle({'waiting_since': 'x', 'human': [{'text': 'q'}], 'answers': [{'text': 'a'}]})['answered'][0]['answers'][0]['text'] == 'a'
assert 'human' not in m.Loop.settle({'human': [{'text': 'a step'}]})
lp.lane = 'loop:kim'; mine = lambda **c: m.Loop.for_me(lp, c)
lp.cfg = {'lane': 'kim', 'me': 'Kim'}
assert mine(assigned_to='kim@example.com') and mine(assigned_to=None), 'a persons lane: its own cards and unassigned ones'
assert not mine(assigned_to='jarvis@example.com') and not mine(assigned_to='lee@example.com', loop_attempts=1), 'never the bots or someone elses'
assert mine(assigned_to='jarvis@example.com', claimed_by='loop:kim'), 'a card it already holds'
lp.cfg = {'assignee': 'Jarvis'}
assert mine(assigned_to='jarvis@example.com') and mine(assigned_to=None), 'the bots cards and unassigned ones'
assert not mine(assigned_to='kim@example.com'), 'a card of a person is left to them'
assert m.Loop.for_me(lp, {'assigned_to': 'jarvis@example.com'}, table_only=True) and not m.Loop.for_me(lp, {'assigned_to': None}, table_only=True), 'a table-only product: only the bots cards'
assert mine(assigned_to='kim@example.com', qa={'branch': 'loop/x'}) and mine(assigned_to='kim@example.com', loop_attempts=1), 'its own card, back from the reviewer'
assert m.hub_said('Claimed T26-1 for loop:kim').startswith('Claimed'), 'the old plain answer'
assert m.hub_said('{\"ok\": true, \"by\": \"k\", \"done\": [\"Claimed T26-1 for loop:kim\"]}').startswith('Claimed'), 'the answer in JSON'
assert not m.hub_said('{\"ok\": false, \"done\": [\"Claimed\"]}').startswith('Claimed') and not m.hub_said('{\"ok\": true, \"done\": [\"Not claimed: T26-2\"]}').startswith('Claimed'), 'a refusal is never a claim'
ok = dict(rv={'verdict': 'pass', 'model': 'x'}, pv={'ok': True}, flags=[], human=[])
def hold(title='Fix the menu on phones', files=('app/menu.tsx',), cfg={'auto_merge': True}, prod={}, **k):
    a = dict(ok, **k); return m.merge_hold(cfg, prod, {'title': title}, {'title': title, 'files': [{'path': f} for f in files]}, a['rv'], a['pv'], a['flags'], a['human'])
assert hold() == '' and hold(cfg={}) and hold(prod={'auto_merge': False}), 'only when switched on, and a product can say no'
assert hold('Change the Pro price') and hold('Send the day-2 email') and hold(files=('lib/stripe/pay.ts',)) and hold('New privacy text'), 'money, law and customer messages wait for a person'
assert hold(flags=['large change']) and hold(human=[{'text': 'apply it'}]) and hold(pv={'ok': False}), 'flags, steps and a bad preview wait'
assert hold(rv={'verdict': 'pass'}) and hold(rv={'verdict': 'pass', 'model': 'x', 'second': {'blockers': [1]}}), 'no real review, or a second reviewer who objects, waits'
calls = []; state = {'r': {'mergeable': 'MERGEABLE', 'statusCheckRollup': [{'conclusion': 'SUCCESS'}]}}
def fgh(*a, timeout=60):
    calls.append(a); return json.dumps(state['r']) if 'statusCheckRollup,mergeable' in a else '[]'
keep = m.gh, m.event, m.log; m.gh = fgh; m.event = m.log = lambda *a, **k: None
class FH:
    def stage(self, c, st, **f): c['stage'] = st
    def comment(self, c, t): pass
lp.hub = FH(); card = {'code': 'T26-1'}; pull = {'url': 'u', 'number': 1, 'headRefOid': 'abc'}; prod = {'repo': 'o/r'}
assert m.Loop.merge(lp, prod, card, pull, {}, {}) == '' and card['stage'] == 'Releasing'
assert any('--match-head-commit' in c and 'abc' in c for c in calls), 'only the commit that was reviewed'
assert any(c[:2] == ('pr', 'create') for c in calls), 'a release PR is opened when there is none'
for bad in ([{'conclusion': 'FAILURE'}], []):
    calls.clear(); state['r']['statusCheckRollup'] = bad; card = {'code': 'T26-1'}
    assert m.Loop.merge(lp, prod, card, pull, {}, {}) and 'stage' not in card and not any(c[:2] == ('pr', 'merge') for c in calls), 'failed or missing checks are never merged'
m.gh, m.event, m.log = keep
import tempfile; hf = tempfile.mktemp(suffix='.json'); os.environ['JARVIS_LOOP_HUB_FAKE'] = hf
json.dump({'tasks': [{'id': 'a', 'code': 'T26-1', 'product': 'p', 'stage': 'Building', 'claimed_by': 'loop:sam'},
                     {'id': 'b', 'code': 'T26-2', 'product': 'p', 'stage': 'Approved'},
                     {'id': 'c', 'code': 'T26-3', 'product': 'q', 'stage': 'Approved'}], 'comments': []}, open(hf, 'w'))
h = m.Hub({})
assert h._fake('claim_task', {'taskId': 'T26-2', 'claimer': 'loop:kim'}).startswith('Not claimed'), 'one card in progress per product, as 0158'
assert h._fake('claim_task', {'taskId': 'T26-3', 'claimer': 'loop:kim'}).startswith('Claimed')
os.unlink(hf); del os.environ['JARVIS_LOOP_HUB_FAKE']
PY"
check "loop: an unknown command is refused, not run as a pass" "! HOME='$RH' python3 '$RB/jarvis-loop' stauts >/dev/null 2>&1 && [ \"\$(HOME='$RH' python3 '$RB/jarvis-loop' stauts >/dev/null 2>&1; echo \$?)\" = 2 ]"
check "loop config: defaults filled in and typos named" "HOME='$RH' python3 '$RB/jarvis-loop' config --json | python3 -c 'import json,sys; d=json.load(sys.stdin); p=d[\"config\"][\"products\"][\"shop\"]; sys.exit(not (p[\"release_branch\"]==\"main\" and not d[\"problems\"]))'"
# stop hook: the checks are the base branch's, so a run can't weaken them; it must be on its own branch
git -C "$G" add -A >/dev/null; git -C "$G" -c user.name=t -c user.email=t@t commit -q -m checks; git -C "$G" update-ref refs/remotes/origin/dev HEAD
git -C "$G" checkout -q -b loop/t26-9; echo 'true' > "$G/.jarvis/checks"; echo x > "$G/f.txt"
check "stop hook: a run that rewrites .jarvis/checks still gets the base branch's checks" "[ \"\$(echo '{\"session_id\": \"s3\", \"cwd\": \"$G\"}' | HOME='$RH' python3 '$RB/jarvis-loop-check' 2>/dev/null; echo \$?)\" = 2 ]"
git -C "$G" stash -q -u; git -C "$G" checkout -q dev
check "stop hook: on the base branch while the run's branch exists, it asks to switch back" "[ \"\$(echo '{\"session_id\": \"s4\", \"cwd\": \"$G\"}' | HOME='$RH' JARVIS_LOOP_BRANCH=loop/t26-9 python3 '$RB/jarvis-loop-check' 2>'$R/hook.err'; echo \$?)\" = 2 ] && grep -q 'Check out .loop/t26-9.' '$R/hook.err'"
# rehearse: a copy of cards (here a small file) through the real dispatcher on a fake world, weeks in seconds
cat > "$R/cards.json" <<'JSON'
{"cards": [{"title": "Fix the cart button on phones", "product": "shop", "owner": "Jarvis", "description": "The cart button does nothing on phones."},
 {"title": "Decision: which price for Pro?", "product": "shop", "owner": "Kim decides", "description": "Which price?"},
 {"title": "Add the sitemap for blog posts", "product": "shop", "owner": "", "description": "Add the posts to the sitemap."}]}
JSON
echo '{"enabled": true, "lane": "kim", "me": "Kim", "products": {"shop": {"repo": "org/shop"}}}' > "$R/reh-loop.json"
check "loop rehearse: real-looking cards through the real dispatcher on a fake clock; decisions stay with people" "(cd / && HOME='$RH' JARVIS_LOOP_CONFIG='$R/reh-loop.json' python3 '$RB/jarvis-loop' rehearse --cards '$R/cards.json' --days 3 --json) > '$R/reh.json' && python3 -c '
import json,sys; d=json.load(open(sys.argv[1]))
assert d[\"approved\"]==2 and len(d[\"not_for_the_loop\"])==1 and not d[\"problems\"], d[\"problems\"]
assert d[\"done\"]>=1 and d[\"builds\"]>=2, (d[\"done\"], d[\"builds\"])' '$R/reh.json'"

# --- migrations are Jarvis's job: jarvis-db-migrate (classify, snapshot, apply, check) and the loop applying them
DM=$L/dbm; DMH=$DM/home; mkdir -p "$DMH/.config/jarvis" "$DMH/.local/bin"
DBM=$KIT/$W/jarvis-db-migrate
printf 'alter table purchases add column if not exists day2_sent_at timestamptz;\ncreate table if not exists email_optouts (id uuid primary key, buyer uuid references buyers(id) on delete cascade);\ncreate index if not exists eo_buyer on email_optouts (buyer);\ndrop policy if exists p on email_optouts;\n-- drop table purchases; (a comment)\n' > "$DM/add.sql"
check "db-migrate classify: additive SQL (add column, create table/index, on delete cascade, drop policy, comments) is Jarvis's" \
  "HOME='$DMH' python3 '$DBM' classify '$DM/add.sql' --json | jq -e '.destructive == false' >/dev/null"
for sql in "drop table old_orders;" "alter table t drop column c;" "delete from t where x;" "truncate t;" "alter table t rename to u;" "alter table t alter column c type text;" "do \$\$ begin delete from t; end \$\$;"; do
  printf '%s\n' "$sql" > "$DM/bad.sql"
  check "db-migrate classify: '$sql' stays a person's, with why" "! HOME='$DMH' python3 '$DBM' classify '$DM/bad.sql' --json > '$DM/c.json'; jq -e '.destructive == true and (.reason | length > 5)' '$DM/c.json' >/dev/null"
done
check "db-migrate: no token on the machine → exit 2, nothing sent" "env -u SUPABASE_ACCESS_TOKEN HOME='$DMH' JARVIS_SUPABASE_API=http://127.0.0.1:9 python3 '$DBM' apply --project abcdefghij '$DM/add.sql' --json > '$DM/nt.json'; [ \$? = 2 ] && jq -e '.state == \"no_token\"' '$DM/nt.json' >/dev/null"
cat > "$DM/api.py" <<'PY'
import http.server, json, sys
log = open(sys.argv[1], "a")
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        q = json.loads(self.rfile.read(int(self.headers["Content-Length"])))["query"]
        log.write(json.dumps({"path": self.path, "auth": self.headers.get("Authorization"), "q": q}) + "\n"); log.flush()
        if "to_regclass" in q and " as ok" in q: out = [{"ok": "purchases" in q}]
        elif "count(*)" in q: out = [{"n": 2}]
        elif "json_agg" in q: out = [{"rows": [{"id": 1}, {"id": 2}]}]
        elif "order by ordinal_position" in q: out = [{"column_name": "id"}]
        elif q.startswith("select ("): out = [{f"c{i}": True for i in range(20)}]
        else: out = []
        b = json.dumps(out).encode(); self.send_response(201); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
s = http.server.HTTPServer(("127.0.0.1", 0), H); print(s.server_address[1], flush=True); s.serve_forever()
PY
python3 "$DM/api.py" "$DM/api.log" > "$DM/port" & APID=$!
for _ in $(seq 50); do [ -s "$DM/port" ] && break; sleep 0.1; done
echo 'SUPABASE_ACCESS_TOKEN=sbp_testtoken0000' > "$DMH/.config/jarvis/secrets.env"
cat > "$DM/order.py" <<'PY'
import json, sys
qs = [json.loads(l) for l in open(sys.argv[1])]
i = next(n for n, x in enumerate(qs) if x['q'].startswith('alter table purchases'))
assert all(x['q'].lstrip().lower().startswith('select') for x in qs[:i]), 'only reads before the migration'
assert any('json_agg' in x['q'] for x in qs[:i]) and qs[-1]['q'].startswith('select (')
assert all(x['path'] == '/v1/projects/abcdefghij/database/query' and x['auth'] == 'Bearer sbp_testtoken0000' for x in qs)
PY
HOME=$DMH JARVIS_SUPABASE_API=http://127.0.0.1:$(cat "$DM/port") python3 "$DBM" apply --project abcdefghij "$DM/add.sql" --name supabase/migrations/0030_x.sql --json > "$DM/ap.json"; rc=$?
SNAP=$(find "$DMH/.local/state/jarvis/db-snapshots/abcdefghij" -name 'public.purchases.json' 2>/dev/null | head -1)
check "db-migrate apply: snapshot first (read-only), then the SQL, then a check; token from secrets.env, never printed" \
  "[ $rc = 0 ] && jq -e '.state == \"applied\" and ([.checked[] | select(.ok)] | length) == 3' '$DM/ap.json' >/dev/null && python3 '$DM/order.py' '$DM/api.log' && [ -n '$SNAP' ] && [ \"\$(stat -c %a '$SNAP')\" = 600 ] && jq -e '.rows_count == 2 and (.rows | length) == 2' '$SNAP' >/dev/null && ! grep -q sbp_ '$DM/ap.json'"
kill "$APID" 2>/dev/null
cat > "$DM/covers.py" <<'PY'
import sys, importlib.machinery, importlib.util
l = importlib.machinery.SourceFileLoader('jl', sys.argv[1]); m = importlib.util.module_from_spec(importlib.util.spec_from_loader('jl', l)); l.exec_module(m)
mig = ['supabase/migrations/0030_day2_email.sql', 'supabase/fr/migrations/0010_day2_email.sql']
for t in ['Portugal: run supabase/migrations/0030_day2_email.sql.', 'Apply the migrations after merging #105 (see DB steps).',
          'Apply the four migrations listed under DB steps.', 'Each adds purchases.day2_sent_at, additive only. Back up first.',
          'PT pdm_explorer: supabase/migrations/0030_day2_email.sql; FR plu_explorer: supabase/fr/migrations/0010_day2_email.sql',
          'Review and merge PR #612, then release it to production.']:
    assert m.loop_covers(t, mig), t
for t in ['Approve the new privacy-notice text in all five languages.', 'Run supabase/migrations/0099_other.sql by hand.',
          'Delete the test customer rows from orders.']:
    assert not m.loop_covers(t, mig), t
assert not m.loop_covers('Each adds a column, additive only.', [])
PY
check "loop: a report step the loop already does isn't listed twice (merge the PR, apply the migrations, the files, 'additive')" \
  "python3 '$DM/covers.py' '$RB/jarvis-loop'"
cat > "$DM/fake-dbm" <<'SH'
#!/bin/sh
case $1 in
  token) [ -e "$HOME/tok" ] ;;
  apply) echo "$*" >> "$HOME/applied"; echo '{"state": "applied", "checked": []}' ;;
esac
SH
chmod +x "$DM/fake-dbm"
cat > "$DM/notice.py" <<'PY'
import json, os, subprocess, sys, importlib.machinery, importlib.util
loop, d, kit = sys.argv[1:4]
home = d + '/lhome'; os.makedirs(home + '/.config/jarvis', exist_ok=True)
open(home + '/.config/jarvis/kit.env', 'w').write('JARVIS_USER_NAME=Kim\n')
os.environ.update(HOME=home, JARVIS_LOOP_STATE=home + '/state', JARVIS_LOOP_HUB_FAKE=d + '/hub.json', JARVIS_HUB_SERVER='',
                  JARVIS_HUMAN_BIN=kit + '/modules/core/home/.local/bin/jarvis-human', JARVIS_DB_MIGRATE_BIN=d + '/fake-dbm')
json.dump({'tasks': [{'id': 'x9', 'code': 'T26-9', 'product': 'shop', 'stage': 'Done'}], 'comments': []}, open(d + '/hub.json', 'w'))
l = importlib.machinery.SourceFileLoader('jl', loop); m = importlib.util.module_from_spec(importlib.util.spec_from_loader('jl', l)); l.exec_module(m)
m.gh = lambda *a, **k: 'alter table t add column c int;'
m.notify = lambda *a, **k: None
lp = m.Loop({'lane': 'kim', 'me': 'Kim', 'products': {'shop': {'repo': 'org/shop', 'supabase': {'supabase/migrations': 'shopproject1'}}}})
for i in range(3):
    lp.st['db'][f'org/shop:supabase/migrations/00{i}_x.sql'] = {'card': 'T26-9', 'product': 'shop', 'repo': 'org/shop', 'pr': 5,
        'file': f'supabase/migrations/00{i}_x.sql', 'sha': 's', 'state': 'pending', 'since': '2026-12-19 10:00', 'tries': 0}
lp.apply_db(); lp.apply_db()
jh = lambda: json.loads(subprocess.run([os.environ['JARVIS_HUMAN_BIN'], 'list', '--json', '--no-scan'], capture_output=True, text=True).stdout)
opened = [i for i in jh()['items'] if i['open'] and 'access token' in i['text']]
assert len(opened) == 1, opened
assert not os.path.exists(home + '/applied')
open(home + '/tok', 'w').close(); lp.apply_db()
assert not [i for i in jh()['items'] if i['open'] and 'access token' in i['text']], 'the notice is ticked off'
assert open(home + '/applied').read().count('--project shopproject1') == 3
assert all(v['state'] == 'applied' for v in lp.st['db'].values())
assert 'Jarvis applied' in open(d + '/hub.json').read()
PY
check "loop: no Supabase token → one item in For you (not one per migration), closed once there is a token; then applied" \
  "python3 '$DM/notice.py' '$RB/jarvis-loop' '$DM' '$KIT'"

# --- jarvis-loop: assignment decides who builds (a bot lane takes the bot's cards of any Hub product; a person's lane
#     only its person's). Fake Hub with a products table, fake agent; the bot lane has a checkout of one table repo.
A=$L/assign; mkdir -p "$A/repos/rent"; git -C "$A/repos/rent" init -q && git -C "$A/repos/rent" remote add origin https://github.com/org/rent.git
cat > "$A/hub.json" <<'JSON'
{"products": [
  {"key": "rent", "repo": "org/rent", "owner_email": "robin@example.com", "reviewer_email": "robin@example.com", "lane": "mini", "active": true},
  {"key": "farm", "repo": "org/farm", "owner_email": "robin@example.com", "reviewer_email": "robin@example.com", "lane": "mini", "active": true},
  {"key": "old", "repo": "org/old", "active": false},
  {"key": "elsewhere", "repo": "org/rent", "lane": "other", "active": true}],
 "tasks": [
  {"id": "r1", "code": "T26-11", "title": "Rent: bot card", "product": "rent", "stage": "Approved", "status": "sprint", "assigned_to": "jarvis@example.com", "blocked": false, "loop_attempts": 0},
  {"id": "r2", "code": "T26-12", "title": "Rent: Kim's card", "product": "rent", "stage": "Approved", "status": "sprint", "assigned_to": "kim@example.com", "blocked": false, "loop_attempts": 0},
  {"id": "f1", "code": "T26-13", "title": "Farm: bot card", "product": "farm", "stage": "Approved", "status": "sprint", "assigned_to": "jarvis@example.com", "blocked": false, "loop_attempts": 0},
  {"id": "o1", "code": "T26-14", "title": "Old: bot card", "product": "old", "stage": "Approved", "status": "sprint", "assigned_to": "jarvis@example.com", "blocked": false, "loop_attempts": 0},
  {"id": "e1", "code": "T26-17", "title": "Elsewhere: bot card", "product": "elsewhere", "stage": "Approved", "status": "sprint", "assigned_to": "jarvis@example.com", "blocked": false, "loop_attempts": 0},
  {"id": "s1", "code": "T26-15", "title": "Shop: Lee's card", "product": "shop", "stage": "Approved", "status": "sprint", "priority": "high", "assigned_to": "lee@example.com", "blocked": false, "loop_attempts": 0},
  {"id": "s2", "code": "T26-16", "title": "Shop: Kim's card", "product": "shop", "stage": "Approved", "status": "sprint", "assigned_to": "kim@example.com", "blocked": false, "loop_attempts": 0}],
 "comments": []}
JSON
alane() {   # $1 = name, $2 = loop.json: a throwaway HOME with a fake agent and a For you that records what it's told
  local h=$A/$1; mkdir -p "$h/.config/jarvis" "$h/.local/bin"
  cp "$W/jarvis-loop" "$W/jarvis-loop-check" "$h/.local/bin/"; printf '#!/bin/sh\nexit 0\n' > "$h/.local/bin/jarvis-log"
  printf '#!/bin/sh\nexit 0\n' > "$h/.local/bin/jarvis-notify"; printf '#!/bin/sh\nexec sleep 4\n' > "$h/.local/bin/jarvis-agent"
  printf '#!/bin/sh\n[ "$1" = add ] && echo "$2" >> "$HOME/foryou" && echo "added u1: $2"\nexit 0\n' > "$h/.local/bin/jarvis-human"
  chmod +x "$h/.local/bin/"*; echo "$2" > "$h/.config/jarvis/loop.json"
  echo "{\"rent\": {\"repo\": \"$A/repos/rent\"}, \"rentdesk\": {\"repo\": \"$A/repos/rent\"}}" > "$h/.config/jarvis/agents.json"
}
atick() { HOME=$A/$1 JARVIS_HUMAN_BIN=$A/$1/.local/bin/jarvis-human JARVIS_LOOP_HUB_FAKE=$A/hub.json python3 "$A/$1/.local/bin/jarvis-loop" tick >> "$A/ticks.log" 2>&1; }
acard() { python3 -c 'import json,sys; t=[t for t in json.load(open(sys.argv[1]))["tasks"] if t["code"]==sys.argv[2]][0]; print(t.get(sys.argv[3]))' "$A/hub.json" "$1" "$2"; }
alane kim '{"enabled": true, "lane": "kim", "me": "Kim", "hours": [0, 24], "weekends": true, "products": {"shop": {"repo": "org/shop"}, "rent": {"repo": "org/rent"}}}'
alane mini '{"enabled": true, "lane": "mini", "me": "Robin", "assignee": "Jarvis", "hours": [0, 24], "weekends": true, "budget": {"max_parallel_builds": 4}}'
atick kim
check "loop assign: a person's lane leaves a bot-assigned card alone, even for its own product" "[ \"\$(acard T26-11 claimed_by)\" = None ] && [ \"\$(acard T26-11 stage)\" = Approved ]"
check "loop assign: a person's lane claims its person's card, never someone else's" "[ \"\$(acard T26-16 claimed_by)\" = loop:kim ] && [ \"\$(acard T26-15 claimed_by)\" = None ] && [ \"\$(acard T26-12 claimed_by)\" = loop:kim ]"
python3 - "$A/hub.json" <<'PY'
import json, sys; d = json.load(open(sys.argv[1]))
for t in d["tasks"]:   # Kim's rent card back to waiting, so the product is free for the bot
    if t["code"] == "T26-12": t.update(stage="Approved", status="sprint", claimed_by=None, assigned_to="kim@example.com")
json.dump(d, open(sys.argv[1], "w"))
PY
atick mini; atick mini
check "loop assign: the bot lane claims the bot's card of a product only in the Hub's products table" "[ \"\$(acard T26-11 claimed_by)\" = loop:mini ] && [ \"\$(acard T26-11 stage)\" = Building ] && grep -q 'Build started by loop:mini' '$A/hub.json'"
check "loop assign: the bot lane leaves a person's card, inactive products, another lane's products and products it has no checkout of" "[ \"\$(acard T26-12 claimed_by)\" = None ] && [ \"\$(acard T26-17 claimed_by)\" = None ] && [ \"\$(acard T26-14 claimed_by)\" = None ] && [ \"\$(acard T26-13 claimed_by)\" = None ] && [ \"\$(acard T26-15 claimed_by)\" = None ]"
check "loop assign: no checkout is said once in For you" "[ \"\$(grep -c \"can't build farm: no checkout of org/farm on this machine; add agents.json entry or clone\" '$A/mini/foryou')\" = 1 ] && [ \"\$(wc -l < '$A/mini/foryou')\" = 1 ]"

# --- without reviewers ("reviewers": false): what passes merges by itself, only money waits for an approver
if out=$(python3 "$KIT/modules/work/home/.local/bin/jarvis-loop" simulate --no-reviewers 2>&1); then ok "simulate --no-reviewers: $(grep -c '✓ ' <<<"$out") promises kept on a fake world"; else bad "simulate --no-reviewers:"; grep '✗\|!' <<<"$out" | sed 's/^/    /'; fi
check "simulate --no-reviewers: a passing PR with an open question merges, and a price change waits" "grep -q '✓ T26-201: a passing PR with an open question merges' <<<\"\$out\" && grep -q '✓ T26-202: a changed price waits' <<<\"\$out\""
if out=$(HOME=$T/loop-alone python3 - "$KIT/modules/work/home/.local/bin/jarvis-loop" 2>&1 <<'PY'
import importlib.machinery, importlib.util, json, sys
l = importlib.machinery.SourceFileLoader("lp", sys.argv[1]); sp = importlib.util.spec_from_loader("lp", l); m = importlib.util.module_from_spec(sp); sys.argv = ["x"]; l.exec_module(m)
D = lambda f, *ls: f"diff --git a/{f} b/{f}\n--- a/{f}\n+++ b/{f}\n@@ -1,2 +1,2 @@\n" + "\n".join(ls) + "\n"
for f, a, b in (("lib/prices.ts", "  monthly: 19.99,", "  monthly: 24.99,"), ("app/pt/pricing/page.tsx", "<b>19 €</b>", "<b>24 €</b>"), ("lib/credits.ts", "price_cents: 900 // pro", "price_cents: 1200 // pro")):
    assert len(m.price_changes(D(f, "-" + a, "+" + b))) == 1, f
for f, a, b in (("lib/prices.ts", "  monthly: 19.99,", "    monthly: 19.99,"), ("app/a.tsx", 'className="mt-4"', 'className="mt-6"'), ("tests/prices.test.ts", "price: 19", "price: 24"), ("docs/prices.md", "19 €", "24 €"),
                ("package.json", '"plan": "1.2.3"', '"plan": "1.2.4"'), ("lib/marketing/prices.ts", "price: 1", "price: 2")):
    assert not m.price_changes(D(f, "-" + a, "+" + b)), f
assert not m.price_changes(D("lib/prices.ts", "+  yearly: 199,")), "a price that is only added is for the review to flag"
big = "".join(D(f"f{i}.ts", *(f"+line {i} {j}" for j in range(400))) for i in range(12)) + D("one.ts", *(f"+long {j} " + "x" * 90 for j in range(3000)))
parts = m.diff_parts(big, 60_000); joined = "".join(parts)
assert len(parts) > 3 and all(len(p) <= 60_000 for p in parts), [len(p) for p in parts]
assert all(l in joined for l in big.splitlines() if l.startswith("+")), "every line is in some part"
assert m.diff_parts("") == [""] and m.diff_parts("diff --git a/x b/x\n+1\n") == ["diff --git a/x b/x\n+1\n"]
says = {}; m.gh = lambda *a, **k: json.dumps(says); V = m.Loop.VERCEL
def state(merge="MERGEABLE", *checks): says.update(mergeable=merge, statusCheckRollup=list(checks)); return m.checks_state({"url": "u"}, skip=V)
assert state() == "none" and state("CONFLICTING") == "conflict", "a conflict goes back to the builder"
assert state("MERGEABLE", {"context": "Vercel", "state": "FAILURE"}, {"name": "test", "conclusion": "SUCCESS"}) == "ok", "a blocked deploy says nothing about the code"
assert state("MERGEABLE", {"name": "test", "conclusion": "FAILURE"}) == "failed" and state("MERGEABLE", {"name": "test", "status": "IN_PROGRESS"}) == "pending"
calls = []
def rv(cfg, prod, card, pr, part, extra=""):
    calls.append(part); return {"verdict": "error", "why": "x"} if "BOOM" in part else {"verdict": "pass", "blockers": [], "notes": [], "summary": "s", "money": "", "model": "m"}
m.review = rv
assert m.review_parts({}, {}, {}, {}, "x", [])["verdict"] == "pass"
half = "".join(D(f"g{i}.ts", "+" + "y" * 90_000) for i in range(2)) + D("z.ts", "+BOOM " + "y" * 90_000)
assert m.review_parts({}, {}, {}, {}, half, [])["verdict"] == "error", "one part unread: no verdict"
m.review = lambda *a, **k: {"verdict": "pass", "blockers": [], "notes": [], "summary": "", "model": "m", "second": {"blockers": [{"file": "a", "line": 1, "quote": "q", "trigger": "t", "breaks": "b"}]}}
assert m.review_parts({}, {}, {}, {}, "x", [])["verdict"] == "block", "the second reviewer's evidence goes back to the builder"
assert m.section("## Questions\n- One?\n- None\n\n## Other\n- no", "Questions") == ["One?"] and m.section("nothing", "Questions") == []
for t in ("Raise the monthly price", "It costs 12 € a month", "a paid plan of the maps service"): assert m.MONEY_RX.search(t), t
for t in ("Which label is clearer?", "Use the left or the right menu?"): assert not m.MONEY_RX.search(t), t
for y in ("Yes", "yes, go", "ok", "Sim", "👍 yes"): assert m.YES_RX.match(y) and not m.NO_RX.match(y), y
for n in ("No", "não", "Don't"): assert m.NO_RX.match(n), n
assert not m.YES_RX.match("Is this a yes?") and not m.YES_RX.match("💶 Waiting for a yes from Kim")
print("fine")
PY
) && [ "$out" = fine ]; then ok "without reviewers: price lines, large diffs in parts, GitHub's checks, a yes and a no"; else bad "without reviewers: $(tail -3 <<<"$out")"; fi
Q=$KIT/modules/work/home/.local/bin/jarvis-db-migrate; mkdir -p "$T/sql"
sqlq() { echo "$2" > "$T/sql/m.sql"; python3 "$Q" classify "$T/sql/m.sql" --additive-only > /dev/null; [ $? = "$1" ]; }
check "jarvis-db-migrate --additive-only: adding passes" "sqlq 0 'create table a.x(id int); alter table a.x enable row level security; revoke all on a.x from anon;' && sqlq 0 'alter table a.x add column n int; update a.x set n = 1 where n is null; alter table a.x alter column n set not null;' && sqlq 0 'drop policy if exists p on a.x; create policy p on a.x for select using (true);' && sqlq 0 'insert into a.x values (1) on conflict do nothing;'"
check "jarvis-db-migrate --additive-only: rewriting, taking away and dropping don't" "sqlq 3 'update a.x set price = 2;' && sqlq 3 'drop policy if exists p on a.x;' && sqlq 3 'revoke all on a.x from anon;' && sqlq 3 'alter table a.x alter column n set not null;' && sqlq 3 'insert into a.x values (1) on conflict (id) do update set n = 2;' && sqlq 3 'drop table a.x;'"
check "jarvis-agent: a product whose database isn't ours gets no migration rule, and a lane without reviewers no steps for a person" "grep -q 'JARVIS_NO_DB_WRITES:-}\" = 1 ] && DB_RULE=' '$KIT/modules/agents/home/.local/bin/jarvis-agent' && grep -q 'JARVIS_NO_REVIEWERS:-}\" = 1 ] && PERSON_RULE=' '$KIT/modules/agents/home/.local/bin/jarvis-agent'"
HC=$T/hook-alone; mkdir -p "$HC/home" "$HC/repo/.jarvis"; (cd "$HC/repo" && git init -q -b dev && echo 'test -f ok.txt' > .jarvis/checks && git add -A && git -c user.name=t -c user.email=t@example.com commit -qm a && git update-ref refs/remotes/origin/dev HEAD && git switch -qc loop/x && echo 1 > ok.txt && git add -A && git -c user.name=t -c user.email=t@example.com commit -qm b)
hookrun() { echo "{\"session_id\":\"$1\",\"cwd\":\"$HC/repo\"}" | env -u JARVIS_RESULT_FILE -u JARVIS_LOOP_STATE HOME="$HC/home" JARVIS_LOOP_CARD=T26-7 JARVIS_NO_REVIEWERS=1 python3 "$KIT/modules/work/home/.local/bin/jarvis-loop-check" > /dev/null 2>&1; echo $?; }
rec() { python3 -c "import json; d=json.load(open('$HC/home/.local/state/jarvis/loop/tests/T26-7.json')); print(d['sha'][:7], d['ok'])"; }
check "stop hook: a pass is written down for exactly that commit" "[ \"\$(hookrun a)\" = 0 ] && [ \"\$(rec)\" = \"\$(git -C '$HC/repo' rev-parse --short=7 HEAD) True\" ]"
check "stop hook: uncommitted work has to be committed first in a lane without reviewers" "echo 2 > '$HC/repo/ok.txt'; [ \"\$(hookrun b)\" = 2 ]; git -C '$HC/repo' checkout -q ok.txt"
check "stop hook: a failing check is written down as one" "git -C '$HC/repo' rm -q ok.txt && git -C '$HC/repo' -c user.name=t -c user.email=t@example.com commit -qm c; [ \"\$(hookrun c)\" = 2 ] && rec | grep -q False"
check "without reviewers: the product that has waited longest builds next, so a long queue never starves the others" "[ \"\$(HOME=$T/loop-turn python3 - '$KIT/modules/work/home/.local/bin/jarvis-loop' <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader('lp', sys.argv[1]); sp = importlib.util.spec_from_loader('lp', l); m = importlib.util.module_from_spec(sp); sys.argv = ['x']; l.exec_module(m)
m.log = m.event = lambda *a, **k: None
def order(cfg):
    got = []; lp = m.Loop.__new__(m.Loop); lp.cfg = {'budget': {}, **cfg}; lp.lane = 'loop:x'; lp.st = {'runs': {}, 'last_build': {'a': 20, 'b': 10}}
    lp.used_today = lambda e: 0; lp.budget = lambda k: 1; lp.for_me = lambda c, table_only=False: True; lp.reviewer_load = lambda *a: 0
    lp.hub = type('H', (), {'claim': lambda self, c, lane: True})(); lp.start_build = lambda k, p, c: got.append(k) or True
    card = lambda k: {'code': 'T26-' + k, 'stage': 'Approved', 'product': k}
    lp.start_new({k: {'repo': 'o/' + k} for k in 'abc'}, {k: [card(k)] for k in 'abc'}); return got
print(order({'reviewers': False}), order({}))
PY
)\" = \"['c'] ['a']\" ]"
