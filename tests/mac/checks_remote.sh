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
case "$1" in --json) echo '[{"id":"sess-1","title":"Billing agent","folder":"acme-site","state":"working","live":true},{"id":"sess-2","title":"Copy","folder":"site","state":"idle","live":true}]' ;;
  send) echo "$2|$3" >> "$HOME/sent.log"; [ "$2" = sess-2 ] && exit 2; exit 0 ;; esac
EOS
cat > "$RB/jarvis-jobs" <<'EOS'
#!/bin/bash
case "$1" in stop) echo "stop $2" >> "$HOME/jobs.log"; echo "Stopped: $2" ;; log) echo "- reading the quotes" ;; esac
EOS
cat > "$RB/jarvis-ctl" <<'EOS'
#!/bin/bash
case "$1" in paused) [ -e "$HOME/paused" ] && { echo "Stopped from the phone"; exit 0; }; exit 1 ;; pause) echo "$*" > "$HOME/paused" ;; resume) rm -f "$HOME/paused" ;; esac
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
check "...a paired phone sees what waits, what runs and what finished" "jq -e '(.waiting | length) == 1 and .waiting[0].kind == \"approval\" and ([.waiting[0].actions[].key] == [\"approve\", \"reject\"]) and (.jobs[0].id == \"1201-100000-2\") and (.sessions | length) == 2 and (.updates[0].report == true) and .person == \"Sam\"' '$T/remote-state.json'"
rid=$(jq -r '.waiting[0].id' "$T/remote-state.json")
check "...only an item's own buttons can be pressed" "RPOST /api/act '{\"id\":\"$rid\",\"key\":\"session\"}' | grep -q \"isn't one of its buttons\" && RPOST /api/act '{\"id\":\"need:nope\",\"key\":\"approve\"}' | grep -q 'has gone'"
RPOST /api/act "{\"id\":\"$rid\",\"key\":\"approve\"}" > "$T/remote-act.out"
check "...Approve on the phone reaches whoever asked" "grep -q '\"ok\": true' '$T/remote-act.out' && waitfor \"grep -qx approve '$T/remote-approval.out'\""
check "...a report is read by its item; the phone can't name a file" "RGET '/api/report?id=job:1201-100000-1' | grep -q Venues && [ \"\$(rstatus -b '$RC' '$RU/api/report?id=job:..%2F..%2F..%2Fsecret')\" = 404 ] && [ \"\$(rstatus -b '$RC' '$RU/api/report?id=need:..%2F..%2Fsecret')\" = 404 ] && [ \"\$(rstatus -b '$RC' '$RU/secret.md')\" = 404 ]"
RPOST /api/ask '{"text":"Book the dentist\nfor Tuesday"}' > "$T/remote-ask.out"
check "...asking starts a background job, on one line, marked as coming from the phone" "grep -q '\"ok\": true' '$T/remote-ask.out' && waitfor \"grep -qx -- '--quiet --source remote Book the dentist for Tuesday' '$HR/do.log'\""
check "...a message goes to a live session, and one that waits on a question is left alone" "RPOST /api/tell '{\"id\":\"sess-1\",\"text\":\"use the new logo\"}' | grep -q 'Sent to the session' && RPOST /api/tell '{\"id\":\"sess-2\",\"text\":\"hi\"}' | grep -q 'waiting on a question' && RPOST /api/tell '{\"id\":\"sess-9\",\"text\":\"hi\"}' | grep -q 'has ended'"
check "...a job can be stopped, and only a job that exists" "RPOST /api/job/stop '{\"id\":\"1201-100000-2\"}' | grep -q Stopped && grep -qx 'stop 1201-100000-2' '$HR/jobs.log' && RPOST /api/job/stop '{\"id\":\"../x\"}' | grep -q 'No such job'"
RPOST /api/pause '{"on":true}' >/dev/null
check "...Stop everything pauses Jarvis and stops what runs; carrying on lifts it" "grep -qx 'pause --stop Stopped from the phone' '$HR/paused' && RGET /api/state | jq -e '.paused.on' && RPOST /api/pause '{\"on\":false}' | grep -q ok && [ ! -e '$HR/paused' ]"
check "...the screen is shown to a paired phone, and not while the Mac is locked" "[ \"\$(RGET /api/screen)\" = PICTURE ] && touch '$RST/locked' && sleep 1.1 && RGET /api/screen | grep -q 'is locked' && rm '$RST/locked'"
python3 -c 'import json, sys; p = sys.argv[1]; d = json.load(open(p)); d[0]["login"] = "sam@example.com"; json.dump(d, open(p, "w"))' "$RST/remote/devices.json"
check "...a key only works for the Tailscale account that paired it" "[ \"\$(rstatus -b '$RC' '$RU/api/state')\" = 401 ] && [ \"\$(rstatus -b '$RC' -H 'Tailscale-User-Login: other@example.com' '$RU/api/state')\" = 401 ] && [ \"\$(rstatus -b '$RC' -H 'Tailscale-User-Login: sam@example.com' '$RU/api/state')\" = 200 ]"
python3 -c 'import json, sys; p = sys.argv[1]; d = json.load(open(p)); d[0]["login"] = ""; json.dump(d, open(p, "w"))' "$RST/remote/devices.json"
check "...what the phone did is in Jarvis's log" "grep -q '^remote-paired' '$HR/log.log' && grep -q '^remote-answered approve' '$HR/log.log' && grep -q '^remote-asked Book the dentist' '$HR/log.log'"
kill "$(cat "$T/remote.pid")" 2>/dev/null; sleep 0.3
printf 'JARVIS_REMOTE_PORT=%s\nJARVIS_REMOTE_ASK=0\nJARVIS_REMOTE_SCREEN=0\n' "$RPORT" > "$HR/.config/jarvis/kit.env"; : > "$HR/do.log"
( cd "$HR" && exec env HOME="$HR" PATH="$RB:$PATH" "$RB/jarvis-remote" serve > "$T/remote-serve.log" 2>&1 & echo $! > "$T/remote.pid" )
waitfor "curl -s -o /dev/null '$RU/'"
check "...JARVIS_REMOTE_ASK=0 and JARVIS_REMOTE_SCREEN=0: the phone can't hand over work or see the screen" "[ \"\$(rstatus -b '$RC' -X POST -H 'X-Jarvis-Remote: 1' -d '{\"text\":\"x\"}' '$RU/api/ask')\" = 403 ] && [ ! -s '$HR/do.log' ] && [ \"\$(rstatus -b '$RC' '$RU/api/screen')\" = 409 ] && RGET /api/state | jq -e '.ask == false and .screen == false'"
check "...jarvis-remote forget unpairs a phone" "RENV '$RB/jarvis-remote' devices | grep -q 'paired' && RENV '$RB/jarvis-remote' forget all | grep -q 'Unpaired 1 phone' && [ \"\$(rstatus -b '$RC' '$RU/api/state')\" = 401 ]"
kill "$(cat "$T/remote.pid")" 2>/dev/null
check "...the page takes what the Mac says as text, never as markup" "! grep -q 'innerHTML\|insertAdjacentHTML\|document.write' '$HR/.local/share/jarvis/remote/index.html'"
check "...it is off until switched on: its service is not among the ones the install starts" "[ -f '$KIT/modules/mac/home/.config/systemd/user/jarvis-remote.service' ] && ! grep -q 'jarvis-remote' '$KIT/modules/mac/module.conf'"
