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
