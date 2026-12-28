# shellcheck shell=bash
# tests/jobs.sh — sourced by tests/run.sh: background jobs (jarvis-do, jarvis-jobs). A job whose process has gone is
# "lost", with a finished time; one that is alive, or may still be, is left alone; every job notes its process.
JH=$T/jobs-home; JJ=$JH/.local/share/jarvis/jobs; mkdir -p "$JH/.local/bin" "$JJ"
cp "$KIT"/modules/core/home/.local/bin/jarvis-{jobs,do,hud} "$JH/.local/bin/"
printf '#!/bin/sh\nsleep "${FAKE_CLAUDE_SECS:-0}"\necho \x27{"type":"result","result":"All done.","is_error":false}\x27\n' > "$JH/.local/bin/jarvis-claude"; chmod +x "$JH/.local/bin/jarvis-claude"   # Claude itself, pretend
JB() { env -u XDG_RUNTIME_DIR HOME="$JH" PATH="$JH/.local/bin:$PATH" "$@"; }
J1() { jq -r --arg k "$2" '.[$k] // ""' "$JJ/$1/job.json"; }
ago() { jq -nr --argjson s "$1" 'now - $s | todate'; }
job() {   # job ID SECONDS-AGO [JSON]: a record that says running, its file as old as its start
  mkdir -p "$JJ/$1"; jq -n --arg id "$1" --arg at "$(ago "$2")" --argjson x "${3:-{\}}" '{id: $id, task: ("job " + $id), status: "running", started: $at} + $x' > "$JJ/$1/job.json"
  touch -d "$(ago "$2")" "$JJ/$1/job.json"
}
(exit 0) & gone=$!; wait "$gone"
sleep 300 & live=$!; livestart=$(JB jarvis-jobs pidstart "$live")
bash -c 'exec -a "jarvis-do pretend" sleep 300' & old=$!
python3 -c 'import os, sys, time
p = os.fork()
if not p: os._exit(0)
print(p, flush=True); time.sleep(300)' > "$T/zombie" & zparent=$!
for _ in $(seq 50); do [ -s "$T/zombie" ] && break; sleep 0.1; done; zombie=$(cat "$T/zombie"); sleep 0.2

check "a process has a start mark that stays the same; one that has gone has none" "[ -n '$livestart' ] && [ \"\$(JB jarvis-jobs pidstart $live)\" = '$livestart' ] && [ -z \"\$(JB jarvis-jobs pidstart $gone)\" ]"
job dead 7200 "{\"pid\": $gone}"; job deadmark 7200 "{\"pid\": $gone, \"pidStart\": \"x\"}"
echo working > "$JJ/dead/log.txt"; touch -d "$(ago 3600)" "$JJ/dead/log.txt"
job reused 7200 "{\"pid\": $live, \"pidStart\": \"another-start\"}"   # the number now belongs to another program
job reusedold 7200 "{\"pid\": $live}"                                # ...and a record from before start marks
job zombie 7200 "{\"pid\": $zombie, \"pidStart\": \"x\"}"
job alive 200000 "{\"pid\": $live, \"pidStart\": \"$livestart\"}"
job aliveold 200000 "{\"pid\": $old}"
job nopidnew 3600; job nopidold 90000; job shortover 700 '{"timeout": 600}'; job shortunder 500 '{"timeout": 600}'; job longunder 90000 '{"timeout": 100000}'
job finished 7200 "{\"pid\": $gone, \"status\": \"done\", \"spoken\": \"Fine.\", \"finished\": \"2026-01-01T00:00:00Z\"}"
cp "$JJ/finished/job.json" "$T/finished.json"
JB jarvis-jobs reap
check "a running job whose process has gone is lost, with a finished time and a plain reason" "[ \"\$(J1 dead status) \$(J1 deadmark status)\" = 'lost lost' ] && [ \"\$(J1 dead spoken)\" = 'This job stopped before it finished.' ] && jq -e '.finished | fromdate' '$JJ/deadmark/job.json' >/dev/null"
check "...finished is its last sign of life, not the moment somebody looked" "jq -e '(now - (.finished | fromdate)) as \$a | \$a > 3500 and \$a < 3700' '$JJ/dead/job.json' && [ -z \"\$(find '$JJ/dead/job.json' -newermt '-30 minutes')\" ]"
check "a process number that another program has now doesn't keep a job running, with a start mark or without" "[ \"\$(J1 reused status) \$(J1 reusedold status)\" = 'lost lost' ] && kill -0 $live"
check "a process that ended and wasn't cleared away counts as gone" "[ \"\$(J1 zombie status)\" = lost ] || [ ! -r /proc/$zombie/stat ]"
check "a job whose process is alive stays running, however long it takes" "[ \"\$(J1 alive status) \$(J1 aliveold status)\" = 'running running' ]"
check "a job without a process is lost once older than its timeout (a day, or its own), not before" "[ \"\$(J1 nopidold status) \$(J1 shortover status)\" = 'lost lost' ] && [ \"\$(J1 nopidnew status) \$(J1 shortunder status) \$(J1 longunder status)\" = 'running running running' ] && jq -e '.finished | fromdate' '$JJ/nopidold/job.json' >/dev/null"
check "a job that had ended is left exactly as it was" "cmp -s '$JJ/finished/job.json' '$T/finished.json'"
check "the list shows a lost job as one that went wrong; the island counts only the ones still running" "JB jarvis-jobs list 30 | grep -q '⚠️ dead ' && JB jarvis-jobs say | grep -q '^5 running'"
job islanddead 7200 "{\"pid\": $gone}"
check "the island finds a dead job by itself" "[ \"\$(JB jarvis-hud info 2>/dev/null | jq .agents)\" = 5 ] && [ \"\$(J1 islanddead status)\" = lost ]"
kill "$live" "$old" "$zparent" 2>/dev/null; wait "$live" "$old" "$zparent" 2>/dev/null

rm -rf "$JJ"; id=$(FAKE_CLAUDE_SECS=60 JB jarvis-do --quiet "Tidy the notes" 2>"$T/jobs-do.err" | tail -1); JB jarvis-jobs reap
check "a job from jarvis-do notes its process and start mark from the start, and counts as running" "[ \"\$(J1 '$id' status)\" = running ] && [ \"\$(J1 '$id' pid)\" -gt 0 ] && [ -n \"\$(J1 '$id' pidStart)\" ] && [ \"\$(JB jarvis-jobs pidstart \"\$(J1 '$id' pid)\")\" = \"\$(J1 '$id' pidStart)\" ]"
p=$(J1 "$id" pid); tree() { local c; for c in $(pgrep -P "$1"); do echo "$c"; tree "$c"; done; }
kill -9 "$p" $(tree "$p") 2>/dev/null; sleep 0.3; JB jarvis-jobs say > "$T/jobs-say"
check "...killed outright, it is lost and no longer counted" "[ \"\$(J1 '$id' status)\" = lost ] && jq -e '.finished | fromdate' '$JJ/$id/job.json' >/dev/null && grep -q '^0 running' '$T/jobs-say'"
nopid=$(cd "$KIT/modules" && grep -rlE "status: ?\"running\"|\"status\": \"running\"|status=\"running\"" --include='jarvis-*' */home/.local/bin | while read -r f; do grep -q 'job\.json' "$f" && ! grep -q pidStart "$f" && echo "$f"; done)
check "every script that starts a job notes its start mark${nopid:+: }$nopid" "[ -z '$nopid' ]"
