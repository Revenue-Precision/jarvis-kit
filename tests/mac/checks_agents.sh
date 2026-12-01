# shellcheck shell=bash
# Sourced by tests/mac.sh (section 12): jarvis-agents on a Mac, where launchd runs the agents and there is no journal.
# The same answers as on Linux, from the systemctl stand-in (launchd.py), the start stamps, the logs launchd writes and
# the job folders. Its own pretend Mac (section 10 removed the first), with a launchctl that says per agent whether it
# is running and how it last ended. Everything here is made up (Sam, a leads agent).
HC=$T/home-agents; FAKEC=$T/fake-agents; mkdir -p "$HC" "$FAKEC" "$FAKE_STATE/agents-print"
cat > "$FAKEC/launchctl" <<'EOF'
#!/bin/bash
echo "$*" >> "$FAKE_STATE/agents-launchctl.log"
case $1 in
  print) lab=${2##*/}; s=$FAKE_STATE/agents-print/$lab
         if [ -f "$s" ]; then cat "$s"; exit 0; fi
         [ -f "$HOME/Library/LaunchAgents/$lab.plist" ] || exit 113
         printf '\tstate = not running\n\truns = 0\n\tlast exit code = (never exited)\n' ;;
  *) exit 0 ;;
esac
EOF
chmod +x "$FAKEC/launchctl"
MC() { env HOME="$HC" JARVIS_OS_OVERRIDE=Darwin PATH="$FAKEC:$FAKE:$PATH" JARVIS_HS="$FAKE/hs" FAKE_STATE="$FAKE_STATE" "$@"; }
MC "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install-agents.log" 2>&1
CBM=$HC/.local/bin; CUM=$HC/.config/systemd/user; CLOG=$HC/.local/state/jarvis/logs; RAN=$HC/.local/state/jarvis/ran
SCC() { MC env PATH="$HC/.local/share/jarvis/mac/shims:$FAKEC:$FAKE:$PATH" systemctl --user "$@"; }
check "jarvis-agents is installed on a Mac, through the Mac launcher, with the review's timer switched off" "[ \"\$(head -1 '$CBM/jarvis-agents')\" = '#!/bin/bash $HC/.local/share/jarvis/mac/jrun-py' ] && [ -f '$CUM/jarvis-agents-review.timer' ] && ! SCC is-enabled --quiet jarvis-agents-review.timer"

# a leads agent of Sam's own, with a brief and a job of its last run; a watch-folder routine (as jarvis-routine writes it)
printf '[Unit]\nDescription=Jarvis daily leads\n[Service]\nType=oneshot\nExecStart=%%h/.local/bin/jarvis-leads\n' > "$CUM/jarvis-leads.service"
printf '[Timer]\nOnCalendar=Mon..Fri 09:30\n[Install]\nWantedBy=timers.target\n' > "$CUM/jarvis-leads.timer"
printf '#!/bin/bash\necho leads\n' > "$CBM/jarvis-leads"; chmod +x "$CBM/jarvis-leads"
mkdir -p "$HC/.claude/skills/leads"; echo '# Leads skill: shops at example.com' > "$HC/.claude/skills/leads/SKILL.md"
printf '[Unit]\nDescription=Jarvis routine: Inbox tidy\n\n[Service]\nType=oneshot\nExecStart=%%h/.local/bin/jarvis-routine run inbox-tidy-e1716 --scheduled\n' > "$CUM/jarvis-routine-inbox-tidy-e1716.service"
printf '[Unit]\nDescription=Jarvis routine: Inbox tidy\n\n[Path]\nPathChanged=%s/Inbox\n\n[Install]\nWantedBy=default.target\n' "$HC" > "$CUM/jarvis-routine-inbox-tidy-e1716.path"
SCC enable --now jarvis-leads.timer jarvis-eod.timer jarvis-afternoon.timer jarvis-kit-update.timer jarvis-trust.timer jarvis-night.timer jarvis-routine-inbox-tidy-e1716.path >/dev/null 2>&1
NOWC=$(date +%s)
# the leads run started 1000 s ago and finished 70 s ago; it printed its last line 60 s ago (a long run)
LJM=$HC/.local/share/jarvis/jobs/1201-093000-7; mkdir -p "$LJM"; echo '# Leads\nTwo shops.' > "$LJM/result.md"
jq -n --arg s "$(date -u -d "@$((NOWC-1000))" +%FT%TZ)" --arg f "$(date -u -d "@$((NOWC-70))" +%FT%TZ)" '{id:"1201-093000-7", source:"leads", status:"done", spoken:"Two new shops at example.com.", started:$s, finished:$f, session:"0ae0f000-1111-2222-3333-444455556666", cwd:"/tmp"}' > "$LJM/job.json"
RJM=$HC/.local/share/jarvis/jobs/1201-080000-3; mkdir -p "$RJM"
jq -n --arg s "$(date -u -d "@$((NOWC-400))" +%FT%TZ)" '{id:"1201-080000-3", source:"routine:inbox-tidy-e1716", status:"done", spoken:"Filed four new files.", started:$s}' > "$RJM/job.json"
# what launchd says: the afternoon nudge is running, kit-update ended with an error, night was killed by a signal
printf '\tstate = running\n\tpid = 4242\n' > "$FAKE_STATE/agents-print/com.jarvis.jarvis-afternoon"
printf '\tstate = not running\n\truns = 3\n\tlast exit code = 1\n' > "$FAKE_STATE/agents-print/com.jarvis.jarvis-kit-update"
printf '\tstate = not running\n\truns = 2\n\tlast terminating signal = Terminated: 15\n' > "$FAKE_STATE/agents-print/com.jarvis.jarvis-night"
# eod printed and has no stamp (an agent from before the stamps); trust prints nothing (--quiet), only its stamp says it ran;
# kit-update's log is from an older run than its start stamp; leads printed at the end of its long run
mkdir -p "$CLOG" "$RAN"; printf 'wrote the wrap\nnothing carried over\n' > "$CLOG/jarvis-eod.log"; touch -d "@$((NOWC-3600))" "$CLOG/jarvis-eod.log"
: > "$CLOG/jarvis-trust.log"; touch -d "@$((NOWC-600))" "$RAN/jarvis-trust"
printf 'updated to v1.2, 3 files changed\n' > "$CLOG/jarvis-kit-update.log"; touch -d "@$((NOWC-259200))" "$CLOG/jarvis-kit-update.log"; touch -d "@$((NOWC-300))" "$RAN/jarvis-kit-update"
printf 'leads: done, 2 shops\n' > "$CLOG/jarvis-leads.log"; touch -d "@$((NOWC-60))" "$CLOG/jarvis-leads.log"

MC "$CBM/jarvis-agents" list --json > "$T/agents-mac.json" 2>"$T/agents-mac.err"; rc=$?
check "jarvis-agents list --json on a Mac: contract v2's keys and types" "[ $rc = 0 ] && python3 - '$T/agents-mac.json' <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
S, I, B, N = str, int, bool, type(None)
top = {'agents': list, 'groups': list, 'running': I, 'waiting': I, 'nextReview': (I, N), 'reviewRunning': B, 'theme': S, 'you': S}
agent = {'id': S, 'unit': S, 'name': S, 'group': S, 'state': S, 'running': B, 'lastRun': (I, N), 'nextRun': (I, N),
         'schedule': S, 'summary': S, 'detail': S, 'report': S, 'jobId': S, 'sessionId': S, 'script': S, 'brief': S,
         'questions': I, 'suggestions': I}
def same(o, spec):
    return set(o) == set(spec) and all(isinstance(o[k], t) and not (t is I and isinstance(o[k], bool)) for k, t in spec.items())
assert same(d, top) and d['agents'] and all(same(a, agent) for a in d['agents'])
assert all(set(g) == {'key', 'title', 'side'} for g in d['groups']) and d['you'] == 'Sam' and d['theme'] == 'plain'
PY"
AM() { jq -r --arg id "$1" ".agents[] | select(.id==\$id) | $2" "$T/agents-mac.json"; }
check "every installed jarvis-* timer is an agent once, a watched folder too; the review's own is not" "python3 -c \"
import json, os, sys
d = json.load(open('$T/agents-mac.json')); ids = [a['id'] for a in d['agents']]
want = sorted([f[7:-6] for f in os.listdir('$CUM') if f.startswith('jarvis-') and f.endswith('.timer') and f != 'jarvis-agents-review.timer'] + ['routine-inbox-tidy-e1716'])
assert sorted(ids) == want and len(ids) == len(set(ids)), (ids, want)\""
check "Mac: running from launchd's state, failed from the last exit code or a signal, off when not switched on, ok otherwise" "[ \"\$(AM afternoon .state)\" = running ] && [ \"\$(AM kit-update .state)\" = failed ] && [ \"\$(AM night .state)\" = failed ] && [ \"\$(AM watch .state)\" = off ] && [ \"\$(AM watch .nextRun)\" = null ] && [ \"\$(AM eod .state)\" = ok ] && [ \"\$(AM leads .state)\" = ok ]"
check "...the stand-in says a signal ended it the way systemd does" "SCC show -p Id,ActiveState,Result jarvis-night.service | grep -qx 'Result=signal' && AM night .detail | grep -q 'stopped by a signal'"
nextcal() { python3 -c "
import datetime as dt, sys
t = dt.datetime.fromtimestamp($NOWC).replace(second=0, microsecond=0) + dt.timedelta(minutes=1)
days, hh, mm = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
while not ((days == 'all' or t.weekday() < 5) and t.hour == hh and t.minute == mm): t += dt.timedelta(minutes=1)
print(int(t.timestamp()))" "$@"; }
check "Mac: next run from the timer's OnCalendar (weekdays 18:00)" "[ \"\$(AM eod .nextRun)\" = \"\$(nextcal wd 18 0)\" ] && [ \"\$(AM eod .schedule)\" = 'Mon..Fri 18:00' ]"
check "Mac: an agent that prints nothing still shows its last run (its start stamp), and its next run counts from it" "[ \"\$(AM trust .state)\" = ok ] && [ \"\$(AM trust .lastRun)\" = $((NOWC-600)) ] && [ \"\$(AM trust .nextRun)\" = $((NOWC-600+1800)) ] && [ \"\$(AM trust .schedule)\" = 'every 30min' ]"
check "Mac: last run from the start stamp, else the log launchd writes, else the job that ran" "[ \"\$(AM eod .lastRun)\" = $((NOWC-3600)) ] && [ \"\$(AM kit-update .lastRun)\" = $((NOWC-300)) ] && [ \"\$(AM watch .lastRun)\" = null ]"
check "Mac: a run longer than 5 minutes keeps its job, session and report (the log was written at its end)" "[ \"\$(AM leads .lastRun)\" = $((NOWC-1000)) ] && [ \"\$(AM leads .jobId)\" = 1201-093000-7 ] && [ \"\$(AM leads .sessionId)\" = 0ae0f000-1111-2222-3333-444455556666 ] && [ \"\$(AM leads .summary)\" = 'Two new shops at example.com.' ] && [ \"\$(AM leads .report)\" = '$LJM/result.md' ]"
check "Mac: no journal, so an agent that only prints is summed up from its log; an older run's lines don't count" "[ \"\$(AM eod .summary)\" = 'wrote the wrap nothing carried over' ] && [ \"\$(AM kit-update .summary)\" = '' ] && AM kit-update .detail | grep -q '^The last run failed: it ended with an error'"
check "Mac: a routine has its own name, its jobs, and a watch-folder one is listed" "[ \"\$(AM routine-inbox-tidy-e1716 .name)\" = 'Inbox tidy' ] && [ \"\$(AM routine-inbox-tidy-e1716 .jobId)\" = 1201-080000-3 ] && [ \"\$(AM routine-inbox-tidy-e1716 .summary)\" = 'Filed four new files.' ] && [ \"\$(AM routine-inbox-tidy-e1716 .schedule)\" = 'when ~/Inbox changes' ] && [ \"\$(AM routine-inbox-tidy-e1716 .state)\" = ok ]"
check "Mac: the job, its session, the script and the skill it follows; the kit's groups" "[ \"\$(AM leads .script)\" = '$CBM/jarvis-leads' ] && [ \"\$(AM leads .brief)\" = '$HC/.claude/skills/leads/SKILL.md' ] && [ \"\$(AM eod .group)\" = day ] && [ \"\$(AM leads .group)\" = other ] && [ \"\$(jq -r '.groups[-1].key' '$T/agents-mac.json')\" = other ]"
echo '{"theme":"hud","groups":[{"key":"sales","title":"Sales","side":1,"ids":["leads"]}]}' > "$HC/.config/jarvis/agents-view.json"
check "Mac: agents-view.json groups and theme win" "MC '$CBM/jarvis-agents' list --json | jq -e '(.agents[] | select(.id==\"leads\") | .group) == \"sales\" and .theme == \"hud\"' >/dev/null"
rm -f "$HC/.config/jarvis/agents-view.json"
check "launchd starts every job through ran.sh (BASH_ENV), which notes when it started and forgets itself" "python3 -c \"
import plistlib, sys
d = plistlib.load(open('$HC/Library/LaunchAgents/com.jarvis.jarvis-leads.plist', 'rb'))['EnvironmentVariables']
assert d['BASH_ENV'] == '$HC/.local/state/jarvis/mac/ran.sh' and d['JARVIS_RAN'] == '$RAN/jarvis-leads'\" && rm -f '$RAN/jarvis-leads' && [ \"\$(env BASH_ENV='$HC/.local/state/jarvis/mac/ran.sh' JARVIS_RAN='$RAN/jarvis-leads' bash -c 'echo \"\${JARVIS_RAN:-}\${BASH_ENV:-}\"')\" = '' ] && [ -f '$RAN/jarvis-leads' ]"
check "the systemctl stand-in answers show the way systemd does" "SCC show -p Id,ActiveState,Result jarvis-kit-update.service | grep -qx 'ActiveState=failed' && SCC show -p Id,ActiveState,Result jarvis-kit-update.service | grep -qx 'Result=exit-code' && SCC show -p Description jarvis-eod.service | grep -qx 'Description=Jarvis end-of-day wrap' && SCC show -p ExecStart jarvis-leads.service | grep -q 'argv\\[\\]=$CBM/jarvis-leads' && SCC show -p Id,ActiveState jarvis-routine-inbox-tidy-e1716.path | grep -qx 'ActiveState=active'"
check "...and list-timers --output=json gives next and last run in microseconds, only for what is switched on" "SCC list-timers --all --output=json | jq -e 'any(.[]; .unit == \"jarvis-eod.timer\" and .last == $(( (NOWC-3600) * 1000000 )) and .next > 0 and .activates == \"jarvis-eod.service\") and any(.[]; .unit == \"jarvis-trust.timer\" and .last == $(( (NOWC-600) * 1000000 ))) and all(.[]; .unit != \"jarvis-watch.timer\")' >/dev/null && SCC list-timers | grep -q 'jarvis-eod.timer.*Mon..Fri 18:00'"
check "say on a Mac" "MC '$CBM/jarvis-agents' say | grep -q '^Afternoon task nudge is running and two agents failed\\.$'"
: > "$FAKE_STATE/agents-launchctl.log"
check "run starts the agent through launchd" "MC '$CBM/jarvis-agents' run leads | grep -q '^Started Daily leads' && grep -q 'kickstart .*com.jarvis.jarvis-leads' '$FAKE_STATE/agents-launchctl.log'"
# switching an agent on and off here (moving it from Omarchy): the stand-in makes or removes its LaunchAgent
out=$(MC "$CBM/jarvis-agents" enable watch 2>&1); rc=$?
check "Mac: enable makes the agent's LaunchAgent, and it then shows as switched on, with its next run" "[ $rc = 0 ] && grep -Eq '^Switched on Watch: next run (today|tomorrow) at [0-9]{2}:[0-9]{2}\\.\$' <<<\"\$out\" && [ -f '$HC/Library/LaunchAgents/com.jarvis.jarvis-watch.plist' ] && SCC is-enabled --quiet jarvis-watch.timer && MC '$CBM/jarvis-agents' list --json | jq -e '.agents[] | select(.id==\"watch\") | .state != \"off\" and .nextRun != null' >/dev/null"
out=$(MC "$CBM/jarvis-agents" disable watch 2>&1); rc=$?
check "Mac: disable removes the LaunchAgent, and the agent shows as off again" "[ $rc = 0 ] && [ \"\$out\" = 'Switched off Watch.' ] && [ ! -e '$HC/Library/LaunchAgents/com.jarvis.jarvis-watch.plist' ] && ! SCC is-enabled --quiet jarvis-watch.timer && [ \"\$(MC '$CBM/jarvis-agents' list --json | jq -r '.agents[] | select(.id==\"watch\") | .state')\" = off ]"
: > "$FAKE_STATE/misc.log"; rm -rf "$HC/.local/state/jarvis/term"
check "talk opens a terminal (jarvis-term) with a new Claude session primed with the agent, its title kept" "MC '$CBM/jarvis-agents' talk leads >/dev/null && grep -q 'open -a Terminal .*\\.command' '$FAKE_STATE/misc.log' && grep -q 'CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1 claude -n Daily\\\\ leads\\\\ agent --permission-mode auto' \"\$(ls '$HC'/.local/state/jarvis/term/*.command | head -1)\""
rm -rf "$HC/.local/state/jarvis/term"
check "resume opens the last run's session in a terminal that keeps its title, so a second Resume finds it" "MC '$CBM/jarvis-agents' resume leads >/dev/null && grep -q 'CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1 claude --resume 0ae0f000-1111-2222-3333-444455556666 -n Daily\\\\ leads:\\\\ last\\\\ run' \"\$(ls '$HC'/.local/state/jarvis/term/*.command | head -1)\""
: > "$FAKE_STATE/hs.verbs"
MC "$CBM/jarvis-agents" open leads >/dev/null
check "open shows the report in the reading window (mdview)" "waitfor \"grep -q '^\\[\\\"reader\\\".*Daily leads: last report' '$FAKE_STATE/hs.verbs'\""
pkill -f "mdview $(realpath "$LJM/result.md")" 2>/dev/null
check "ask on a Mac: a quick reply through jarvis-claude, and the chat is kept" "[ \"\$(MC '$CBM/jarvis-agents' ask leads 'How did it go?')\" = ok ] && [ \"\$(MC '$CBM/jarvis-agents' chat leads --json | jq '.messages | length')\" = 2 ]"
MC "$CBM/jarvis-agents" review --wait > "$T/review-mac.out" 2>&1; rc=$?
check "the review runs on a Mac as a read-only jarvis-do job (nothing to suggest from the fake Claude)" "[ $rc = 0 ] && grep -q 'No new suggestions' '$T/review-mac.out' && jq -e '.running == false and .job != null' '$HC/.local/share/jarvis/agents-view/review.json' >/dev/null && jq -e '.opts | index(\"--read-only\") != null and index(\"--no-send\") != null' \"$HC/.local/share/jarvis/jobs/\$(jq -r .job '$HC/.local/share/jarvis/agents-view/review.json')/job.json\" >/dev/null"
