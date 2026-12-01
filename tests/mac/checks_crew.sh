# shellcheck shell=bash
# Sourced by tests/mac.sh (section 12): jarvis-crew on a Mac, where launchd runs the agents and there is no journal. The
# same answers as on Linux, from the systemctl stand-in (launchd.py), the logs launchd writes and the job folders.
# Its own pretend Mac (section 10 removed the first), with a launchctl that says per agent whether it is running and
# how it last ended. Everything here is made up (Sam, a leads agent).
HC=$T/home-crew; FAKEC=$T/fake-crew; mkdir -p "$HC" "$FAKEC" "$FAKE_STATE/crew-print"
cat > "$FAKEC/launchctl" <<'EOF'
#!/bin/bash
echo "$*" >> "$FAKE_STATE/crew-launchctl.log"
case $1 in
  print) lab=${2##*/}; s=$FAKE_STATE/crew-print/$lab
         if [ -f "$s" ]; then cat "$s"; exit 0; fi
         [ -f "$HOME/Library/LaunchAgents/$lab.plist" ] || exit 113
         printf '\tstate = not running\n\truns = 0\n\tlast exit code = (never exited)\n' ;;
  *) exit 0 ;;
esac
EOF
chmod +x "$FAKEC/launchctl"
MC() { env HOME="$HC" JARVIS_OS_OVERRIDE=Darwin PATH="$FAKEC:$FAKE:$PATH" JARVIS_HS="$FAKE/hs" FAKE_STATE="$FAKE_STATE" "$@"; }
MC "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install-crew.log" 2>&1
CBM=$HC/.local/bin; CUM=$HC/.config/systemd/user; CLOG=$HC/.local/state/jarvis/logs
SCC() { MC env PATH="$HC/.local/share/jarvis/mac/shims:$FAKEC:$FAKE:$PATH" systemctl --user "$@"; }
check "jarvis-crew is installed on a Mac, through the Mac launcher, with the council's timer switched off" "[ \"\$(head -1 '$CBM/jarvis-crew')\" = '#!/bin/bash $HC/.local/share/jarvis/mac/jrun-py' ] && [ -f '$CUM/jarvis-crew-council.timer' ] && ! SCC is-enabled --quiet jarvis-crew-council.timer"

# a leads agent of Sam's own, with a brief and a job of its last run
printf '[Unit]\nDescription=Jarvis daily leads\n[Service]\nType=oneshot\nExecStart=%%h/.local/bin/jarvis-leads\n' > "$CUM/jarvis-leads.service"
printf '[Timer]\nOnCalendar=Mon..Fri 09:30\n[Install]\nWantedBy=timers.target\n' > "$CUM/jarvis-leads.timer"
printf '#!/bin/bash\necho leads\n' > "$CBM/jarvis-leads"; chmod +x "$CBM/jarvis-leads"
mkdir -p "$HC/.claude/skills/leads"; echo '# Leads skill: shops at example.com' > "$HC/.claude/skills/leads/SKILL.md"
SCC enable --now jarvis-leads.timer jarvis-eod.timer jarvis-afternoon.timer jarvis-kit-update.timer jarvis-trust.timer jarvis-night.timer >/dev/null 2>&1
NOWC=$(date +%s)
LJM=$HC/.local/share/jarvis/jobs/1201-093000-7; mkdir -p "$LJM"; echo '# Leads\nTwo shops.' > "$LJM/result.md"
jq -n --arg s "$(date -u -d "@$((NOWC-120))" +%FT%TZ)" '{id:"1201-093000-7", source:"leads", status:"done", spoken:"Two new shops at example.com.", started:$s, session:"0ae0f000-1111-2222-3333-444455556666", cwd:"/tmp"}' > "$LJM/job.json"
# what launchd says: the afternoon nudge is running, kit-update ended with an error; eod and trust wrote to their logs
printf '\tstate = running\n\tpid = 4242\n' > "$FAKE_STATE/crew-print/com.jarvis.jarvis-afternoon"
printf '\tstate = not running\n\truns = 3\n\tlast exit code = 1\n' > "$FAKE_STATE/crew-print/com.jarvis.jarvis-kit-update"
mkdir -p "$CLOG"; printf 'wrote the wrap\nnothing carried over\n' > "$CLOG/jarvis-eod.log"; touch -d "@$((NOWC-3600))" "$CLOG/jarvis-eod.log"
echo "trusted 2 folders" > "$CLOG/jarvis-trust.log"; touch -d "@$((NOWC-600))" "$CLOG/jarvis-trust.log"

MC "$CBM/jarvis-crew" list --json > "$T/crew-mac.json" 2>"$T/crew-mac.err"; rc=$?
check "jarvis-crew list --json on a Mac: the contract's keys and types" "[ $rc = 0 ] && python3 - '$T/crew-mac.json' <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
S, I, B, N = str, int, bool, type(None)
top = {'agents': list, 'groups': list, 'running': I, 'waiting': I, 'nextReview': (I, N), 'you': S}
agent = {'id': S, 'unit': S, 'name': S, 'group': S, 'state': S, 'running': B, 'lastRun': (I, N), 'nextRun': (I, N),
         'schedule': S, 'summary': S, 'report': S, 'jobId': S, 'sessionId': S, 'script': S, 'brief': S, 'questions': I, 'suggestions': I}
def same(o, spec):
    return set(o) == set(spec) and all(isinstance(o[k], t) and not (t is I and isinstance(o[k], bool)) for k, t in spec.items())
assert same(d, top) and d['agents'] and all(same(a, agent) for a in d['agents'])
assert all(set(g) == {'key', 'title', 'side'} for g in d['groups']) and d['you'] == 'Sam'
PY"
AM() { jq -r --arg id "$1" ".agents[] | select(.id==\$id) | $2" "$T/crew-mac.json"; }
check "every installed jarvis-* timer is an agent once; the council's own is not" "python3 -c \"
import json, os, sys
d = json.load(open('$T/crew-mac.json')); ids = [a['id'] for a in d['agents']]
want = sorted(f[7:-6] for f in os.listdir('$CUM') if f.startswith('jarvis-') and f.endswith('.timer') and f != 'jarvis-crew-council.timer')
assert sorted(ids) == want and len(ids) == len(set(ids)), (ids, want)\""
check "Mac: running from launchd's state, failed from the last exit code, off when not switched on, ok otherwise" "[ \"\$(AM afternoon .state)\" = running ] && [ \"\$(AM kit-update .state)\" = failed ] && [ \"\$(AM watch .state)\" = off ] && [ \"\$(AM watch .nextRun)\" = null ] && [ \"\$(AM eod .state)\" = ok ] && [ \"\$(AM leads .state)\" = ok ]"
nextcal() { python3 -c "
import datetime as dt, sys
t = dt.datetime.fromtimestamp($NOWC).replace(second=0, microsecond=0) + dt.timedelta(minutes=1)
days, hh, mm = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
while not ((days == 'all' or t.weekday() < 5) and t.hour == hh and t.minute == mm): t += dt.timedelta(minutes=1)
print(int(t.timestamp()))" "$@"; }
check "Mac: next run from the timer's OnCalendar (weekdays 18:00, every day 02:00)" "[ \"\$(AM eod .nextRun)\" = \"\$(nextcal wd 18 0)\" ] && [ \"\$(AM night .nextRun)\" = \"\$(nextcal all 2 0)\" ] && [ \"\$(AM eod .schedule)\" = 'Mon..Fri 18:00' ]"
check "Mac: next run from OnUnitActiveSec counts from the last run" "[ \"\$(AM trust .nextRun)\" = $((NOWC-600+1800)) ] && [ \"\$(AM trust .schedule)\" = 'every 30min' ]"
check "Mac: last run from the log launchd writes, or the job that ran after it" "[ \"\$(AM eod .lastRun)\" = $((NOWC-3600)) ] && [ \"\$(AM leads .lastRun)\" = $((NOWC-120)) ] && [ \"\$(AM watch .lastRun)\" = null ]"
check "Mac: no journal, so an agent that only prints is summed up from its log" "[ \"\$(AM eod .summary)\" = 'wrote the wrap nothing carried over' ] && [ \"\$(AM leads .summary)\" = 'Two new shops at example.com.' ]"
check "Mac: the job, its session, the script and the skill it follows; the kit's blocks" "[ \"\$(AM leads .jobId)\" = 1201-093000-7 ] && [ \"\$(AM leads .sessionId)\" = 0ae0f000-1111-2222-3333-444455556666 ] && [ \"\$(AM leads .script)\" = '$CBM/jarvis-leads' ] && [ \"\$(AM leads .brief)\" = '$HC/.claude/skills/leads/SKILL.md' ] && [ \"\$(AM eod .group)\" = day ] && [ \"\$(AM leads .group)\" = other ] && [ \"\$(jq -r '.groups[-1].key' '$T/crew-mac.json')\" = other ]"
echo '{"groups":[{"key":"sales","title":"Sales","side":1,"ids":["leads"]}]}' > "$HC/.config/jarvis/crew.json"
check "Mac: crew.json groups win" "[ \"\$(MC '$CBM/jarvis-crew' list --json | jq -r '.agents[] | select(.id==\"leads\") | .group')\" = sales ]"
rm -f "$HC/.config/jarvis/crew.json"
check "the systemctl stand-in answers show the way systemd does" "SCC show -p Id,ActiveState,Result jarvis-kit-update.service | grep -qx 'ActiveState=failed' && SCC show -p Id,ActiveState,Result jarvis-kit-update.service | grep -qx 'Result=exit-code' && SCC show -p Description jarvis-eod.service | grep -qx 'Description=Jarvis end-of-day wrap' && SCC show -p ExecStart jarvis-leads.service | grep -q 'argv\\[\\]=$CBM/jarvis-leads'"
check "...and list-timers --output=json gives next and last run in microseconds, only for what is switched on" "SCC list-timers --all --output=json | jq -e 'any(.[]; .unit == \"jarvis-eod.timer\" and .last == $(( (NOWC-3600) * 1000000 )) and .next > 0 and .activates == \"jarvis-eod.service\") and all(.[]; .unit != \"jarvis-watch.timer\")' >/dev/null && SCC list-timers | grep -q 'jarvis-eod.timer.*Mon..Fri 18:00'"
check "say on a Mac" "MC '$CBM/jarvis-crew' say | grep -q '^Afternoon task nudge is running and Pull and apply jarvis-kit updates from GitHub failed\\.$'"
: > "$FAKE_STATE/crew-launchctl.log"
check "run starts the agent through launchd" "MC '$CBM/jarvis-crew' run leads | grep -q '^Started Daily leads' && grep -q 'kickstart .*com.jarvis.jarvis-leads' '$FAKE_STATE/crew-launchctl.log'"
: > "$FAKE_STATE/misc.log"; rm -rf "$HC/.local/state/jarvis/term"
check "talk opens a terminal (jarvis-term) with a new Claude session primed with the agent" "MC '$CBM/jarvis-crew' talk leads >/dev/null && grep -q 'open -a Terminal .*\\.command' '$FAKE_STATE/misc.log' && grep -q 'claude -n Daily\\\\ leads\\\\ agent --permission-mode auto' \"\$(ls '$HC'/.local/state/jarvis/term/*.command | head -1)\""
rm -rf "$HC/.local/state/jarvis/term"
check "resume opens the last run's session in a terminal" "MC '$CBM/jarvis-crew' resume leads >/dev/null && grep -q 'claude --resume 0ae0f000-1111-2222-3333-444455556666' \"\$(ls '$HC'/.local/state/jarvis/term/*.command | head -1)\""
: > "$FAKE_STATE/hs.verbs"
MC "$CBM/jarvis-crew" open leads >/dev/null
check "open shows the report in the reading window (mdview)" "waitfor \"grep -q '^\\[\\\"reader\\\".*Daily leads: last report' '$FAKE_STATE/hs.verbs'\""
pkill -f "mdview $LJM/result.md" 2>/dev/null
check "ask on a Mac: a quick reply through jarvis-claude, and the chat is kept" "[ \"\$(MC '$CBM/jarvis-crew' ask leads 'How did it go?')\" = ok ] && [ \"\$(MC '$CBM/jarvis-crew' chat leads --json | jq '.messages | length')\" = 2 ]"
MC "$CBM/jarvis-crew" council --wait > "$T/council-mac.out" 2>&1; rc=$?
check "the council runs on a Mac as a jarvis-do job (nothing to suggest from the fake Claude)" "[ $rc = 0 ] && grep -q 'No new suggestions' '$T/council-mac.out' && jq -e '.running == false and .job != null' '$HC/.local/share/jarvis/crew/council.json' >/dev/null"
