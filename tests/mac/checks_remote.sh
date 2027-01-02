# shellcheck shell=bash
# Sourced by tests/mac.sh: Jarvis on your phone (jarvis-remote). The page runs in a throwaway HOME against stand-ins for
# the commands it calls, on a port of its own, and is asked what a phone would ask: nothing without pairing, a code that
# works once and ends after five wrong tries, a key kept only as a fingerprint and tied to the Tailscale account that
# paired it, only an item's own buttons, no file the phone names, and the switches that turn asking and the screen off.
HR=$T/home-remote; RB=$HR/.local/bin; RST=$HR/.local/state/jarvis; RJ=$HR/.local/share/jarvis/jobs; RC=$T/remote-cookies
mkdir -p "$RB" "$HR/.config/jarvis" "$RST/needs" "$RST/permissions" "$RST/remote" "$RJ/1201-100000-1" "$RJ/1201-100000-2" "$HR/.local/share/jarvis"
cp "$KIT/modules/mac/home/.local/bin/jarvis-remote" "$KIT/modules/mac/home/.local/bin/jarvis-needs" "$RB/"
cp -R "$KIT/modules/mac/home/.local/share/jarvis/remote" "$HR/.local/share/jarvis/remote"
RPORT=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
printf 'JARVIS_USER_NAME="Sam"\nJARVIS_REMOTE_PORT=%s\n' "$RPORT" > "$HR/.config/jarvis/kit.env"
cat > "$RB/jarvis-sessions" <<'EOS'
#!/bin/bash
case "$1" in --json) echo '[{"id":"sess-1","title":"Billing agent","folder":"acme-site","state":"working","live":true,"tty":"ttys001"},{"id":"sess-2","title":"Copy","folder":"site","state":"idle","live":true,"tty":"ttys002"},{"id":"sess-4","title":"Chat window","folder":"site","state":"working","live":true,"tty":""}]' ;;
  send) echo "$2|$3" >> "$HOME/sent.log"; [ "$2" = sess-2 ] && exit 2; exit 0 ;; esac
EOS
sed -i.bak 's|{"id":"sess-4","title":"Chat window","folder":"site","state":"working","live":true,"tty":""}\]|{"id":"sess-4","title":"Chat window","folder":"site","state":"working","live":true,"tty":""},{"id":"sess-3","title":"Old work","folder":"x","state":"done","live":false}]|' "$RB/jarvis-sessions"; rm -f "$RB/jarvis-sessions.bak"
mkdir -p "$HR/.claude/projects/-p"
python3 - "$HR/.claude/projects/-p/sess-1.jsonl" <<'EOP'
import json, sys
rows = [{"type": "user", "message": {"role": "user", "content": "Chase the overdue invoices."}},
        {"type": "user", "isMeta": True, "message": {"role": "user", "content": "meta noise"}},
        {"type": "assistant", "message": {"role": "assistant", "content": [{"type": "thinking", "thinking": "SECRETTHOUGHT"}, {"type": "text", "text": "Starting with the list."}, {"type": "tool_use", "name": "Bash", "input": {"command": "jarvis-gmail list --overdue"}}]}},
        {"type": "user", "message": {"role": "user", "content": [{"type": "tool_result", "tool_use_id": "x", "content": "TOOLRESULTBODY"}]}},
        {"type": "assistant", "message": {"role": "assistant", "content": [{"type": "text", "text": "Three are overdue."}]}},
        {"type": "user", "message": {"role": "user", "content": "<system-reminder>HIDDEN</system-reminder>Skip the newest one."}}]
open(sys.argv[1], "w").write("\n".join(json.dumps(r) for r in rows) + "\n")
EOP
# Jarvis Chat's own conversations: one running in a live session (sess-2), one that has stopped, one on another engine
python3 - "$HR/Library/Application Support/jarvis-chat/conversations" <<'EOP'
import json, os, sys, time
d = sys.argv[1]; os.makedirs(d, exist_ok=True); now = int(time.time() * 1000)
conv = lambda cid, **kw: open(os.path.join(d, cid + ".json"), "w").write(json.dumps(dict(id=cid, created=now, **kw)))
conv("20261201-090000-aaaa1111", title="Write the launch email", folder="/x/site", sessionId="sess-2", lastEngine="claude", updated=now,
     entries=[{"kind": "user", "text": "Draft the launch email."}, {"kind": "notice", "text": "Auto: Fast (MODELNOTICE)"},
              {"kind": "tool", "label": "Using Gmail (create draft)", "name": "mcp__g__create_draft", "failed": False, "result": "TOOLRESULTBODY"},
              {"kind": "text", "text": "The draft is in Gmail."}, {"kind": "tool", "label": "Using Hub (post)", "failed": True}])
conv("20261201-080000-bbbb2222", title="Plan the offsite", folder="/x/Work", sessionId="jc-old-1", lastEngine="claude", updated=now - 7200000,
     entries=[{"kind": "user", "text": "Find a venue."}, {"kind": "text", "text": "Three venues fit."}])
conv("20261201-070000-cccc3333", title="Fix the build", folder="/x/app", sessionId="cx-1", lastEngine="codex", updated=now - 9000000, entries=[])
open(os.path.join(d, "broken.json"), "w").write("{not json")
EOP
cat > "$RB/jarvis-agents" <<'EOS'
#!/bin/bash
case "$1" in
  list) echo '[{"id":"daywrap","name":"Day wrap","state":"ok","running":false,"lastRun":1,"nextRun":2,"schedule":"weekdays 18:00","summary":"Done."},{"id":"mkt","name":"Marketing","state":"off","schedule":"weekdays 11:30"}]' ;;
  chat) echo '{"messages":[{"role":"user","text":"Skip Fridays"},{"role":"assistant","text":"Will do."}]}' ;;
  log) echo "02:00 started" ;;
  *) echo "agents $*" >> "$HOME/ctl.log"; echo ok ;; esac
EOS
printf '#!/bin/bash\ncase "$1" in list) echo "[{\\"id\\":\\"inv\\",\\"name\\":\\"Late invoices\\",\\"schedule\\":\\"Mon 09:00\\",\\"paused\\":false}]";; *) echo "routine $*" >> "$HOME/ctl.log";; esac\n' > "$RB/jarvis-routine"
printf '#!/bin/bash\necho "agent $*" >> "$HOME/ctl.log"\n' > "$RB/jarvis-agent"
printf '#!/bin/bash\necho "kit $*" >> "$HOME/ctl.log"; echo "Nothing new."\n' > "$RB/jarvis-kit"
cat > "$RB/jarvis-jobs" <<'EOS'
#!/bin/bash
case "$1" in stop) echo "stop $2" >> "$HOME/jobs.log"; echo "Stopped: $2" ;; log) echo "- reading the quotes" ;; esac
EOS
cat > "$RB/jarvis-ctl" <<'EOS'
#!/bin/bash
case "$1" in paused) [ -e "$HOME/paused" ] && { echo "Stopped from the phone"; exit 0; }; exit 1 ;; pause) echo "$*" > "$HOME/paused" ;; resume) rm -f "$HOME/paused" ;;
  status) echo '{"voice":false,"quiet":true,"gestures":true,"send":true}' ;; set) echo "set $2 $3" >> "$HOME/ctl.log" ;; esac
EOS
printf '#!/bin/bash\necho "$*" >> "$HOME/do.log"\n' > "$RB/jarvis-do"
printf '#!/bin/bash\necho "$*" >> "$HOME/log.log"\n' > "$RB/jarvis-log"
printf '#!/bin/bash\n[ "$1" = screenshot ] && printf PICTURE > "$2"\n' > "$RB/jarvis-mac"
printf '#!/bin/bash\n"$@"; exit $?\n' > "$RB/claude"
chmod +x "$RB"/*
RENV() { env HOME="$HR" PATH="$RB:$PATH" "$@"; }
RENV "$RB/jarvis-needs" list --json >/dev/null 2>&1; sleep 1   # the list only shows what finished after it was first opened
echo '{"id":"1201-100000-1","task":"Find three venues","source":"remote","status":"done","spoken":"Found three."}' > "$RJ/1201-100000-1/job.json"
echo '# Venues' > "$RJ/1201-100000-1/result.md"
echo '{"id":"1201-100000-2","task":"Compare the quotes","source":"remote","status":"running"}' > "$RJ/1201-100000-2/job.json"
echo 'SECRET' > "$HR/secret.md"
( RENV "$RB/jarvis-needs" add --kind approval --title "Send the quote to Acme?" --action approve=Approve --action reject=Reject --wait 120 > "$T/remote-approval.out" 2>&1 & )
( cd "$HR" && exec env HOME="$HR" PATH="$RB:$PATH" "$RB/jarvis-remote" serve > "$T/remote-serve.log" 2>&1 & echo $! > "$T/remote.pid" )
RU=http://127.0.0.1:$RPORT
waitfor "curl -s -o /dev/null '$RU/'"
rcode() { python3 -c 'import hashlib, json, sys, time; print(json.dumps({"code": hashlib.sha256(sys.argv[1].encode()).hexdigest(), "expires": int(time.time()) + 600, "tries": 0}))' "$1" > "$RST/remote/pairing.json"; }
RPOST() { curl -s -b "$RC" -c "$RC" -X POST -H 'X-Jarvis-Remote: 1' -H 'Content-Type: application/json' -d "$2" "$RU$1"; }
RGET() { curl -s -b "$RC" "$RU$1"; }
rstatus() { curl -s -o /dev/null -w '%{http_code}' "$@"; }

check "jarvis-remote: the page is there, and a phone that isn't paired gets nothing" "[ \"\$(rstatus '$RU/')\" = 200 ] && [ \"\$(rstatus '$RU/api/state')\" = 401 ] && [ \"\$(rstatus '$RU/api/screen')\" = 401 ] && [ \"\$(rstatus -X POST -H 'X-Jarvis-Remote: 1' -d '{\"text\":\"x\"}' '$RU/api/ask')\" = 401 ] && [ ! -e '$HR/do.log' ]"
check "...it only listens on this computer itself" "grep -q '(\"127.0.0.1\", port())' '$RB/jarvis-remote'"
RENV "$RB/claude" "$RB/jarvis-remote" pair > "$T/remote-pair.out" 2>&1; rp=$?
check "...a Claude session can't make a pairing code or switch it on" "[ $rp = 1 ] && grep -q \"a Claude session can't\" '$T/remote-pair.out' && [ ! -e '$RST/remote/pairing.json' ] && ! RENV '$RB/claude' '$RB/jarvis-remote' on"
check "...with no code waiting, nothing pairs" "RPOST /api/pair '{\"code\":\"424242\"}' | grep -q 'No pairing code is waiting'"
rcode 424242
for _ in 1 2 3 4 5; do RPOST /api/pair '{"code":"000000"}' > "$T/remote-wrong.out"; done
check "...five wrong tries end a code, and the right one no longer works" "grep -q 'Too many wrong tries' '$T/remote-wrong.out' && RPOST /api/pair '{\"code\":\"424242\"}' | grep -q 'No pairing code is waiting'"
rcode 424242
check "...a request that isn't from the page itself is refused (no header, or another site)" "[ \"\$(rstatus -X POST -d '{\"code\":\"424242\"}' '$RU/api/pair')\" = 403 ] && [ \"\$(rstatus -X POST -H 'X-Jarvis-Remote: 1' -H 'Origin: https://elsewhere.example' -d '{\"code\":\"424242\"}' '$RU/api/pair')\" = 403 ]"
RPOST /api/pair '{"code":"424 242"}' > "$T/remote-paired.out"
check "...the code on the Mac pairs a phone, once" "grep -q '\"ok\": true' '$T/remote-paired.out' && curl -s -X POST -H 'X-Jarvis-Remote: 1' -d '{\"code\":\"424242\"}' '$RU/api/pair' | grep -q 'No pairing code'"
rkey=$(awk '/jarvis_remote/ {print $NF}' "$RC")
check "...Jarvis keeps a fingerprint of the phone's key, never the key, in a folder only you can read" "[ -n '$rkey' ] && ! grep -rq -- '$rkey' '$RST/remote' && [ \"\$(jq -r '.[0].key | length' '$RST/remote/devices.json')\" = 64 ] && [ \"\$(python3 -c 'import os, sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' '$RST/remote')\" = 0o700 ]"
RGET /api/state > "$T/remote-state.json"
check "...a paired phone sees what waits, what runs and what finished" "jq -e '(.waiting | length) == 1 and .waiting[0].kind == \"approval\" and ([.waiting[0].actions[].key] == [\"approve\", \"reject\"]) and (.jobs[0].id == \"1201-100000-2\") and (.sessions | length) == 3 and (.updates[0].report == true) and .person == \"Sam\"' '$T/remote-state.json'"
rid=$(jq -r '.waiting[0].id' "$T/remote-state.json")
check "...only an item's own buttons can be pressed" "RPOST /api/act '{\"id\":\"$rid\",\"key\":\"session\"}' | grep -q \"isn't one of its buttons\" && RPOST /api/act '{\"id\":\"need:nope\",\"key\":\"approve\"}' | grep -q 'has gone'"
RPOST /api/act "{\"id\":\"$rid\",\"key\":\"approve\"}" > "$T/remote-act.out"
check "...Approve on the phone reaches whoever asked" "grep -q '\"ok\": true' '$T/remote-act.out' && waitfor \"grep -qx approve '$T/remote-approval.out'\""
check "...a report is read by its item; the phone can't name a file" "RGET '/api/report?id=job:1201-100000-1' | grep -q Venues && [ \"\$(rstatus -b '$RC' '$RU/api/report?id=job:..%2F..%2F..%2Fsecret')\" = 404 ] && [ \"\$(rstatus -b '$RC' '$RU/api/report?id=need:..%2F..%2Fsecret')\" = 404 ] && [ \"\$(rstatus -b '$RC' '$RU/secret.md')\" = 404 ]"
RPOST /api/ask '{"text":"Book the dentist\nfor Tuesday"}' > "$T/remote-ask.out"
check "...asking starts a background job, on one line, marked as coming from the phone" "grep -q '\"ok\": true' '$T/remote-ask.out' && waitfor \"grep -qx -- '--quiet --source remote Book the dentist for Tuesday' '$HR/do.log'\""
check "...a message goes to a live session, and one that waits on a question is left alone" "RPOST /api/tell '{\"id\":\"sess-1\",\"text\":\"use the new logo\"}' | grep -q 'Sent to the session' && RPOST /api/tell '{\"id\":\"sess-2\",\"text\":\"hi\"}' | grep -q 'waiting on a question' && RPOST /api/tell '{\"id\":\"sess-9\",\"text\":\"hi\"}' | grep -q 'has ended'"
# ---- chats: read what a session said, and carry on with it
RGET /api/chats > "$T/remote-chats.json"; RGET '/api/chat?id=sess-1' > "$T/remote-chat.json"
check "...Chats lists every session Jarvis knows, live and ended, and Jarvis Chat's conversations with them" "jq -e '.chats | length == 6 and (map(.live) == [true, true, true, false, false, false]) and (map(.id) | index(\"sess-2\") == null)' '$T/remote-chats.json'"
check "...a Jarvis Chat conversation running in a session is one row: its own title, the session's state" "jq -e '.chats[] | select(.id == \"jc.20261201-090000-aaaa1111\") | .title == \"Write the launch email\" and .live and .kind == \"jarvis-chat\" and .folder == \"site\"' '$T/remote-chats.json'"
RGET '/api/chat?id=jc.20261201-090000-aaaa1111' > "$T/remote-jchat.json"
check "...a Jarvis Chat conversation reads like a session: you, Jarvis, a line per tool, no model notes or tool output" "jq -e '[.messages[].role] == [\"you\", \"claude\"] and .messages[1].text == \"The draft is in Gmail.\" and .messages[1].tools == [\"Gmail (create draft)\", \"Hub (post) (did not work)\"] and .session.kind == \"jarvis-chat\"' '$T/remote-jchat.json' && ! grep -q 'MODELNOTICE\\|TOOLRESULTBODY' '$T/remote-jchat.json'"
check "...a Jarvis Chat id is checked: a path or a file that isn't a conversation finds nothing" "[ \"\$(rstatus -b '$RC' '$RU/api/chat?id=jc...%2F..%2Fsecret')\" = 404 ] && [ \"\$(rstatus -b '$RC' '$RU/api/chat?id=jc.broken')\" = 404 ]"
check "...a reply to a live Jarvis Chat conversation goes to its session; one on another engine stays on the Mac" "RPOST /api/tell '{\"id\":\"jc.20261201-090000-aaaa1111\",\"text\":\"hi\"}' | grep -q 'waiting on a question' && grep -q '^sess-2|hi' '$HR/sent.log' && RPOST /api/tell '{\"id\":\"jc.20261201-070000-cccc3333\",\"text\":\"go\"}' | grep -q 'another engine'"
RPOST /api/tell '{"id":"jc.20261201-080000-bbbb2222","text":"book the second one"}' > "$T/remote-jcontinue.out"
check "...a stopped Jarvis Chat conversation carries on as a job from its Claude session" "grep -q 'carries on as a job' '$T/remote-jcontinue.out' && waitfor \"grep -q 'Carry on the Jarvis Chat conversation called \\\"Plan the offsite\\\" (Claude session id jc-old-1).*book the second one' '$HR/do.log'\""
check "...a conversation shows what you said and what Claude said, tools as one line each, and nothing else" "jq -e '[.messages[].text] == [\"Chase the overdue invoices.\", \"Starting with the list.\\n\\nThree are overdue.\", \"Skip the newest one.\"] and .messages[1].tools == [\"Bash: jarvis-gmail list --overdue\"] and .session.title == \"Billing agent\"' '$T/remote-chat.json' && ! grep -q 'SECRETTHOUGHT\|TOOLRESULTBODY\|HIDDEN\|meta noise' '$T/remote-chat.json'"
check "...the phone names a session, never a file: a path in its place finds nothing" "[ \"\$(rstatus -b '$RC' '$RU/api/chat?id=..%2F..%2Fsecret')\" = 404 ] && [ \"\$(rstatus -b '$RC' '$RU/api/chat?id=nope')\" = 404 ]"
RPOST /api/tell '{"id":"sess-4","text":"also add a footer"}' > "$T/remote-notty.out"
check "...a live session with no terminal to type into (open in Jarvis Chat) carries on as a job, and its text never goes to the clipboard" "grep -q 'no terminal to type into' '$T/remote-notty.out' && waitfor \"grep -q 'Claude session id sess-4).*also add a footer' '$HR/do.log'\" && ! grep -q 'sess-4|' '$HR/sent.log'"
# a message carried on as a job shows under the conversation: yours, then the answer (or that it is still working)
mkdir -p "$RJ/1201-110000-7" "$RJ/1201-110100-8" "$RJ/1201-110200-9"
echo '{"id":"1201-110000-7","source":"remote","status":"done","started":"2026-12-01T11:00:00Z","spoken":"Booked it.","task":"Carry on the Jarvis Chat conversation called \"Plan the offsite\" (Claude session id jc-old-1); its conversation is in x. The person says, from their phone: book the second one"}' > "$RJ/1201-110000-7/job.json"
echo 'Booked the second venue for Friday.' > "$RJ/1201-110000-7/result.md"
echo '{"id":"1201-110100-8","source":"remote","status":"running","started":"2026-12-01T11:01:00Z","task":"Carry on the Jarvis Chat conversation called \"Plan the offsite\" (Claude session id jc-old-1); its conversation is in x. The person says, from their phone: and email the team"}' > "$RJ/1201-110100-8/job.json"
echo '{"id":"1201-110200-9","source":"remote","status":"done","started":"2026-12-01T11:02:00Z","spoken":"NOPE","task":"Carry on the session (Claude session id other-1). The person says, from their phone: not this chat"}' > "$RJ/1201-110200-9/job.json"
# The order is when each job started (its record says), not when its folder last changed: the first job's answer is
# written after the second one started, and folders made in the same moment have the same time.
touch "$RJ/1201-110000-7"
# a job from the new year sits below the old year's by name (0101-... < 1231-...) but is newer: it must still be the one
# shown. (Its record has no start time, as an old one might: then the folder's own time counts.)
mkdir -p "$RJ/0101-090000-3"
echo '{"id":"0101-090000-3","source":"remote","status":"done","spoken":"NEWYEAR","task":"Carry on the Jarvis Chat conversation called \"Plan the offsite\" (Claude session id jc-old-1); its conversation is in x. The person says, from their phone: anything new this year"}' > "$RJ/0101-090000-3/job.json"
touch "$RJ/0101-090000-3" "$RJ/0101-090000-3/job.json"
RGET '/api/chat?id=jc.20261201-080000-bbbb2222' > "$T/remote-phoneturns.json"
check "...what was sent from the phone as a job shows under its conversation, oldest first: your words, the answer, and \"working\" while it runs; another chat's stay out" "jq -e '[.messages[] | select(.phone) | .text] == [\"book the second one\", \"Booked the second venue for Friday.\", \"and email the team\", \"Working on it. Its answer shows here when it is done.\", \"anything new this year\", \"NEWYEAR\"] and ([.messages[] | select(.phone and .role == \"you\")] | length) == 3 and .messages[-3].pending' '$T/remote-phoneturns.json' && ! grep -q 'NOPE\\|not this chat' '$T/remote-phoneturns.json'"
RPOST /api/tell '{"id":"sess-3","text":"also export PDFs"}' > "$T/remote-continue.out"
check "...a session that has ended carries on as a job that is told to read the end of it first" "grep -q 'carries on as a job' '$T/remote-continue.out' && waitfor \"grep -q 'Carry on the Claude Code session called \\\"Old work\\\" (Claude session id sess-3).*also export PDFs' '$HR/do.log'\""
# ---- agents and control
RGET /api/agents > "$T/remote-agents.json"
check "...Agents lists the scheduled agents, the routines and the switches the phone may flip" "jq -e '(.scheduled | map(.id) == [\"daywrap\", \"mkt\"]) and (.routines[0].id == \"inv\") and .switches == {voice: false, quiet: true, gestures: true} and .control' '$T/remote-agents.json'"
check "...a command runs by name, with its arguments checked: a bad id, an unknown command and a switch it may not flip are refused" "RPOST /api/control '{\"id\":\"agents.run\",\"args\":{\"id\":\"daywrap\"}}' | grep -q '\"ok\": true' && grep -qx 'agents run daywrap' '$HR/ctl.log' && RPOST /api/control '{\"id\":\"agents.run\",\"args\":{\"id\":\"x; rm -rf ~\"}}' | grep -q 'needs something' && RPOST /api/control '{\"id\":\"rm\",\"args\":{}}' | grep -q \"isn't something\" && RPOST /api/control '{\"id\":\"switch\",\"args\":{\"key\":\"send\",\"value\":\"on\"}}' | grep -q 'needs something' && ! grep -q 'set send' '$HR/ctl.log'"
RPOST /api/control '{"id":"agents.enable","args":{"id":"mkt"}}' > "$T/remote-ask1.json"; tok=$(jq -r .confirm "$T/remote-ask1.json")
check "...switching an agent on asks first, and nothing runs until the answer comes back with the one-time word" "jq -e '.ask | test(\"another computer\")' '$T/remote-ask1.json' && ! grep -q 'agents enable' '$HR/ctl.log' && RPOST /api/control '{\"id\":\"agents.enable\",\"args\":{\"id\":\"other\"},\"confirm\":\"$tok\"}' | grep -q '\"confirm\"' && ! grep -q 'agents enable' '$HR/ctl.log'"
RPOST /api/control '{"id":"agents.enable","args":{"id":"mkt"}}' > "$T/remote-ask2.json"; tok=$(jq -r .confirm "$T/remote-ask2.json")
check "...with it, it runs once; the same word again asks again" "RPOST /api/control '{\"id\":\"agents.enable\",\"args\":{\"id\":\"mkt\"},\"confirm\":\"$tok\"}' | grep -q '\"ok\": true' && grep -qx 'agents enable mkt' '$HR/ctl.log' && RPOST /api/control '{\"id\":\"agents.enable\",\"args\":{\"id\":\"mkt\"},\"confirm\":\"$tok\"}' | grep -q '\"confirm\"'"
check "...a switch is flipped, a quick word goes to an agent, a task to a product agent; the log says so" "RPOST /api/control '{\"id\":\"switch\",\"args\":{\"key\":\"voice\",\"value\":\"on\"}}' | grep -q ok && grep -qx 'set voice on' '$HR/ctl.log' && RPOST /api/control '{\"id\":\"agents.ask\",\"args\":{\"id\":\"daywrap\",\"text\":\"Skip Fridays\"}}' | grep -q ok && grep -qx 'agents ask daywrap Skip Fridays' '$HR/ctl.log' && RPOST /api/control '{\"id\":\"agent.run\",\"args\":{\"id\":\"acme\",\"text\":\"fix it\"}}' | grep -q ok && grep -qx 'agent run acme fix it' '$HR/ctl.log' && grep -q '^remote-control switch voice on' '$HR/log.log'"
check "...an agent's chat and log can be read" "RGET '/api/agent/chat?id=daywrap' | jq -e '[.messages[].role] == [\"you\", \"claude\"]' && RGET '/api/agent/log?id=daywrap' | grep -q started"
# ---- the shell: off, then behind its own code
check "...the shell is off unless kit.env says so: no unlocking, no commands" "RPOST /api/shell '{\"cmd\":\"echo hi\"}' | grep -q 'switched off' && RPOST /api/shell/unlock '{\"code\":\"123456\"}' | grep -q 'switched off' && RGET /api/state | jq -e '.shell == {on: false, open: false}'"
printf 'JARVIS_USER_NAME="Sam"\nJARVIS_REMOTE_PORT=%s\nJARVIS_REMOTE_SHELL=1\n' "$RPORT" > "$HR/.config/jarvis/kit.env"
RENV "$RB/claude" "$RB/jarvis-remote" shell-code > "$T/remote-shellcode.out" 2>&1; rsc=$?
check "...a Claude session can't ask for a shell code, and with no code waiting nothing unlocks" "[ $rsc = 1 ] && grep -q \"a Claude session can't\" '$T/remote-shellcode.out' && [ ! -e '$RST/remote/shell-code.json' ] && RPOST /api/shell '{\"cmd\":\"echo hi\"}' | grep -q 'locked' && RPOST /api/shell/unlock '{\"code\":\"135790\"}' | grep -q 'No shell code'"
python3 -c 'import hashlib, json, sys, time; print(json.dumps({"code": hashlib.sha256(sys.argv[1].encode()).hexdigest(), "expires": int(time.time()) + 600, "tries": 0}))' 135790 > "$RST/remote/shell-code.json"
check "...a wrong code is refused; the right one opens the shell, once" "RPOST /api/shell/unlock '{\"code\":\"000000\"}' | grep -q \"isn't the code\" && RPOST /api/shell/unlock '{\"code\":\"135 790\"}' | grep -q '\"ok\": true' && RPOST /api/shell/unlock '{\"code\":\"135790\"}' | grep -q 'No shell code'"
RPOST /api/shell '{"cmd":"echo hi from the phone; false"}' > "$T/remote-shell.out"
check "...an open shell runs a command, says how it ended, and writes it in the log; locking closes it" "jq -e '.code == 1 and (.text | test(\"hi from the phone\"))' '$T/remote-shell.out' && grep -q '^remote-shell echo hi from the phone' '$HR/log.log' && RPOST /api/shell/lock '{}' | grep -q ok && RPOST /api/shell '{\"cmd\":\"id\"}' | grep -q locked"
printf 'JARVIS_USER_NAME="Sam"\nJARVIS_REMOTE_PORT=%s\n' "$RPORT" > "$HR/.config/jarvis/kit.env"
check "...a job can be stopped, and only a job that exists" "RPOST /api/job/stop '{\"id\":\"1201-100000-2\"}' | grep -q Stopped && grep -qx 'stop 1201-100000-2' '$HR/jobs.log' && RPOST /api/job/stop '{\"id\":\"../x\"}' | grep -q 'No such job'"
RPOST /api/pause '{"on":true}' >/dev/null
check "...Stop everything pauses Jarvis and stops what runs; carrying on lifts it" "grep -qx 'pause --stop Stopped from the phone' '$HR/paused' && RGET /api/state | jq -e '.paused.on' && RPOST /api/pause '{\"on\":false}' | grep -q ok && [ ! -e '$HR/paused' ]"
check "...the screen is shown to a paired phone, and not while the Mac is locked" "[ \"\$(RGET /api/screen)\" = PICTURE ] && touch '$RST/locked' && sleep 1.1 && RGET /api/screen | grep -q 'is locked' && rm '$RST/locked'"
python3 -c 'import json, sys; p = sys.argv[1]; d = json.load(open(p)); d[0]["login"] = "sam@example.com"; json.dump(d, open(p, "w"))' "$RST/remote/devices.json"
check "...a key only works for the Tailscale account that paired it" "[ \"\$(rstatus -b '$RC' '$RU/api/state')\" = 401 ] && [ \"\$(rstatus -b '$RC' -H 'Tailscale-User-Login: other@example.com' '$RU/api/state')\" = 401 ] && [ \"\$(rstatus -b '$RC' -H 'Tailscale-User-Login: sam@example.com' '$RU/api/state')\" = 200 ]"
python3 -c 'import json, sys; p = sys.argv[1]; d = json.load(open(p)); d[0]["login"] = ""; json.dump(d, open(p, "w"))' "$RST/remote/devices.json"
check "...what the phone did is in Jarvis's log" "grep -q '^remote-paired' '$HR/log.log' && grep -q '^remote-answered approve' '$HR/log.log' && grep -q '^remote-asked Book the dentist' '$HR/log.log'"
kill "$(cat "$T/remote.pid")" 2>/dev/null; sleep 0.3
printf 'JARVIS_REMOTE_PORT=%s\nJARVIS_REMOTE_ASK=0\nJARVIS_REMOTE_SCREEN=0\nJARVIS_REMOTE_CONTROL=0\n' "$RPORT" > "$HR/.config/jarvis/kit.env"; : > "$HR/do.log"
( cd "$HR" && exec env HOME="$HR" PATH="$RB:$PATH" "$RB/jarvis-remote" serve > "$T/remote-serve.log" 2>&1 & echo $! > "$T/remote.pid" )
waitfor "curl -s -o /dev/null '$RU/'"
check "...JARVIS_REMOTE_ASK=0 and JARVIS_REMOTE_SCREEN=0: the phone can't hand over work or see the screen" "[ \"\$(rstatus -b '$RC' -X POST -H 'X-Jarvis-Remote: 1' -d '{\"text\":\"x\"}' '$RU/api/ask')\" = 403 ] && [ ! -s '$HR/do.log' ] && [ \"\$(rstatus -b '$RC' '$RU/api/screen')\" = 409 ] && RGET /api/state | jq -e '.ask == false and .screen == false'"
check "...JARVIS_REMOTE_CONTROL=0: the phone can read but can't run Jarvis's commands" "[ \"\$(rstatus -b '$RC' -X POST -H 'X-Jarvis-Remote: 1' -d '{\"id\":\"agents.run\",\"args\":{\"id\":\"daywrap\"}}' '$RU/api/control')\" = 403 ] && RGET /api/agents | jq -e '.control == false'"
check "...jarvis-remote forget unpairs a phone" "RENV '$RB/jarvis-remote' devices | grep -q 'paired' && RENV '$RB/jarvis-remote' forget all | grep -q 'Unpaired 1 phone' && [ \"\$(rstatus -b '$RC' '$RU/api/state')\" = 401 ]"
kill "$(cat "$T/remote.pid")" 2>/dev/null
check "...the page takes what the Mac says as text, never as markup" "! grep -q 'innerHTML\|insertAdjacentHTML\|document.write' '$HR/.local/share/jarvis/remote/index.html'"
check "...it is off until switched on: its service is not among the ones the install starts" "[ -f '$KIT/modules/mac/home/.config/systemd/user/jarvis-remote.service' ] && ! grep -q 'jarvis-remote' '$KIT/modules/mac/module.conf'"
