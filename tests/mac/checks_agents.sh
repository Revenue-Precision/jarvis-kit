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
         [ -f "$FAKE_STATE/agents-unloaded/$lab" ] && exit 113   # written, but launchd hasn't loaded it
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
top = {'agents': list, 'groups': list, 'purposes': list, 'groupBy': S, 'running': I, 'waiting': I, 'nextReview': (I, N), 'reviewRunning': B, 'theme': S, 'you': S}
agent = {'id': S, 'unit': S, 'name': S, 'group': S, 'purpose': S, 'state': S, 'running': B, 'lastRun': (I, N), 'nextRun': (I, N),
         'schedule': S, 'summary': S, 'detail': S, 'report': S, 'jobId': S, 'sessionId': S, 'script': S, 'brief': S,
         'questions': I, 'suggestions': I, 'tools': list}
def same(o, spec):
    return set(o) == set(spec) and all(isinstance(o[k], t) and not (t is I and isinstance(o[k], bool)) for k, t in spec.items())
assert same(d, top) and d['agents'] and all(same(a, agent) for a in d['agents'])
# the services an agent works with: an id the app knows a mark for, a name to read, and whether the last run used it
assert all(same(t, {'id': S, 'name': S, 'used': B}) and t['id'] and t['name'] for a in d['agents'] for t in a['tools'])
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
# an agent launchd runs from its LaunchAgent although it is missing from the stand-in's list (an older Jarvis wrote it,
# or the list was lost): it shows as on, with the next run from the LaunchAgent's own schedule, and Switch Off removes it
printf '[Unit]\nDescription=Jarvis tidy-up\n[Service]\nType=oneshot\nExecStart=%%h/.local/bin/jarvis-tidy\n' > "$CUM/jarvis-tidy.service"
printf '[Timer]\nOnCalendar=Mon..Fri 09:30\n[Install]\nWantedBy=timers.target\n' > "$CUM/jarvis-tidy.timer"
python3 - "$HC/Library/LaunchAgents/com.jarvis.jarvis-tidy.plist" "$CLOG/jarvis-tidy.log" <<'PY'
import plistlib, sys
plistlib.dump({"Label": "com.jarvis.jarvis-tidy", "ProgramArguments": ["/bin/true"], "StandardOutPath": sys.argv[2],
               "StartCalendarInterval": [{"Hour": 7, "Minute": 15}, {"Hour": 19, "Minute": 45}]}, open(sys.argv[1], "wb"))
PY
printf 'tidied 3 files\n' > "$CLOG/jarvis-tidy.log"; touch -d "@$((NOWC-120))" "$CLOG/jarvis-tidy.log"
NOWO=$(date +%s)
NEXTO=$(python3 -c "
import datetime as dt
t = dt.datetime.fromtimestamp($NOWO).replace(second=0, microsecond=0) + dt.timedelta(minutes=1)
while (t.hour, t.minute) not in ((7, 15), (19, 45)): t += dt.timedelta(minutes=1)
print(int(t.timestamp()))")
MC "$CBM/jarvis-agents" list --json --fresh > "$T/agents-outside.json" 2>&1
check "Mac: an agent launchd runs from outside the stand-in's list shows as on, with its next run from its LaunchAgent's schedule" "! grep -qx 'jarvis-tidy.timer' '$HC/.local/state/jarvis/mac/units-enabled' && jq -e --argjson n $NEXTO '.agents[] | select(.id==\"tidy\") | .state == \"ok\" and (.nextRun - \$n | fabs) <= 60 and .lastRun == $((NOWC-120))' '$T/agents-outside.json' >/dev/null"
check "...the stand-in's read-only views count it as switched on" "SCC is-enabled --quiet jarvis-tidy.timer && SCC is-active --quiet jarvis-tidy.timer && SCC show -p UnitFileState,ActiveState jarvis-tidy.timer | grep -qx 'UnitFileState=enabled' && SCC list-timers --all --output=json | jq -e 'any(.[]; .unit == \"jarvis-tidy.timer\" and .next > 0)' >/dev/null && SCC list-timers | grep -q '^jarvis-tidy.timer'"
check "...daemon-reload leaves its LaunchAgent as it is (only the list's agents are rewritten)" "SCC daemon-reload && python3 -c \"import plistlib; d = plistlib.load(open('$HC/Library/LaunchAgents/com.jarvis.jarvis-tidy.plist', 'rb')); assert d['ProgramArguments'] == ['/bin/true']\""
mkdir -p "$FAKE_STATE/agents-unloaded"; : > "$FAKE_STATE/agents-unloaded/com.jarvis.jarvis-tidy"
check "...a LaunchAgent launchd hasn't loaded doesn't count: off" "! SCC is-enabled --quiet jarvis-tidy.timer && [ \"\$(MC '$CBM/jarvis-agents' list --json --fresh | jq -r '.agents[] | select(.id==\"tidy\") | .state')\" = off ]"
rm -f "$FAKE_STATE/agents-unloaded/com.jarvis.jarvis-tidy"
out=$(MC "$CBM/jarvis-agents" disable tidy 2>&1); rc=$?
check "...Switch Off removes its LaunchAgent, and it shows as off" "[ $rc = 0 ] && [ \"\$out\" = 'Switched off Tidy-up.' ] && [ ! -e '$HC/Library/LaunchAgents/com.jarvis.jarvis-tidy.plist' ] && ! SCC is-enabled --quiet jarvis-tidy.timer && [ \"\$(MC '$CBM/jarvis-agents' list --json --fresh | jq -r '.agents[] | select(.id==\"tidy\") | .state')\" = off ]"
python3 - "$HC/Library/LaunchAgents/com.jarvis.jarvis-tidy.plist" <<'PY'
import plistlib, sys
plistlib.dump({"Label": "com.jarvis.jarvis-tidy", "ProgramArguments": ["/bin/true"], "StartInterval": 3600}, open(sys.argv[1], "wb"))
PY
MC "$CBM/jarvis-kit" doctor > "$T/doctor-outside.log" 2>&1
check "doctor names an agent scheduled outside Jarvis's list, and the command that hands it over without running it" "grep -q \"1 agent(s) run on a schedule outside Jarvis's list.*: jarvis-tidy.timer\" '$T/doctor-outside.log' && grep -q 'hand them over to Jarvis (this runs nothing): systemctl --user enable jarvis-tidy.timer\$' '$T/doctor-outside.log'"
# the parity check (work) needs PyYAML: the installer lists it as optional, and doctor asks for it once it is in use
printf '#!/bin/sh\n[ "$2" = "import yaml" ] && exit 1\nexec python3 "$@"\n' > "$T/py-noyaml"; chmod +x "$T/py-noyaml"
MC env JARVIS_PYTHON="$T/py-noyaml" "$CBM/jarvis-kit" doctor > "$T/doctor-yaml0.log" 2>&1
echo '{}' > "$HC/.config/jarvis/parity.json"
MC env JARVIS_PYTHON="$T/py-noyaml" "$CBM/jarvis-kit" doctor > "$T/doctor-yaml1.log" 2>&1
MC "$CBM/jarvis-kit" doctor > "$T/doctor-yaml2.log" 2>&1; rm -f "$HC/.config/jarvis/parity.json"
check "Mac: PyYAML is optional for the work module; doctor asks for it (brew install pyyaml) once the parity check is set up" "grep -q 'optional, not installed: pyyaml (work)' '$T/doctor-yaml0.log' && ! grep -q 'parity check' '$T/doctor-yaml0.log' && grep -q 'the parity check (jarvis-parity-daily) can read YAML (PyYAML): brew install pyyaml' '$T/doctor-yaml1.log' && { ! python3 -c 'import yaml' || { grep -q '✓ the parity check (jarvis-parity-daily) can read YAML' '$T/doctor-yaml2.log' && ! grep -q 'not installed: pyyaml' '$T/doctor-yaml2.log'; }; }"
check "...and Linux's work module is as it was (no pyyaml in its own lists)" "! grep -E '^(DEPS|OPTDEPS)=' '$KIT/modules/work/module.conf' | grep -q pyyaml"
: > "$FAKE_STATE/agents-launchctl.log"
SCC enable jarvis-tidy.timer > /dev/null 2>&1
check "...and that command puts it on the list and rewrites its LaunchAgent from the unit file, running nothing" "grep -qx 'jarvis-tidy.timer' '$HC/.local/state/jarvis/mac/units-enabled' && python3 -c \"import plistlib; d = plistlib.load(open('$HC/Library/LaunchAgents/com.jarvis.jarvis-tidy.plist', 'rb')); assert d['ProgramArguments'] == ['$CBM/jarvis-tidy'] and d['StartCalendarInterval'][0]['Hour'] == 9\" && ! grep -Eq 'kickstart|bootstrap' '$FAKE_STATE/agents-launchctl.log'"
SCC disable jarvis-tidy.timer > /dev/null 2>&1; rm -f "$CUM/jarvis-tidy.service" "$CUM/jarvis-tidy.timer" "$CLOG/jarvis-tidy.log"
: > "$FAKE_STATE/misc.log"; rm -rf "$HC/.local/state/jarvis/term"
check "talk opens a terminal (jarvis-term) with a new Claude session primed with the agent, its title kept, in Claude's default permission mode" "MC env JARVIS_AGENTS_OPEN=terminal '$CBM/jarvis-agents' talk leads >/dev/null && grep -q 'open -a Terminal .*\\.command' '$FAKE_STATE/misc.log' && grep -q 'CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1 claude -n Daily\\\\ leads\\\\ agent --permission-mode default' \"\$(ls '$HC'/.local/state/jarvis/term/*.command | head -1)\""
check "...never in auto mode (the agent's report is material to read, not instructions)" "! grep -q 'permission-mode auto' \"\$(ls '$HC'/.local/state/jarvis/term/*.command | head -1)\""
rm -rf "$HC/.local/state/jarvis/term"
check "resume opens the last run's session in a terminal that keeps its title, so a second Resume finds it" "MC env JARVIS_AGENTS_OPEN=terminal '$CBM/jarvis-agents' resume leads >/dev/null && grep -q 'CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1 claude --resume 0ae0f000-1111-2222-3333-444455556666 -n Daily\\\\ leads:\\\\ last\\\\ run' \"\$(ls '$HC'/.local/state/jarvis/term/*.command | head -1)\""
# ...in Jarvis Chat instead, when the app here can open agents (it has --agent-chat in it)
mkdir -p "$HC/Applications/Jarvis Chat.app/Contents/MacOS"; printf '#!/bin/sh\n# knows --agent-chat\n' > "$HC/Applications/Jarvis Chat.app/Contents/MacOS/jarvis-chat"
: > "$FAKE_STATE/misc.log"; rm -rf "$HC/.local/state/jarvis/term"
out=$(MC env JARVIS_AGENTS_OPEN= "$CBM/jarvis-agents" talk leads); MC env JARVIS_AGENTS_OPEN= "$CBM/jarvis-agents" resume leads >/dev/null
check "talk and resume open as chats in Jarvis Chat (open -n -a ... --args --agent-chat talk:<id>): no terminal, no trust question" "waitfor \"grep -q 'open -n -a .*Jarvis Chat.app --args --agent-chat resume:leads' '$FAKE_STATE/misc.log'\" && grep -q 'open -n -a .*Jarvis Chat.app --args --agent-chat talk:leads' '$FAKE_STATE/misc.log' && ! grep -q 'open -a Terminal' '$FAKE_STATE/misc.log' && [ ! -d '$HC/.local/state/jarvis/term' ] && [ \"\$out\" = 'Opened a chat about Daily leads in Jarvis Chat.' ]"
tj=$(MC "$CBM/jarvis-agents" talk leads --json)
check "talk --json says what the chat is: a new session first told about the agent" "echo \"\$tj\" | jq -e '.mode == \"talk\" and .key == \"agents:leads:talk\" and .title == \"Daily leads agent\" and (.prompt | startswith(\"I want to talk about my scheduled Jarvis agent\"))' >/dev/null"
: > "$FAKE_STATE/misc.log"; MC env JARVIS_AGENTS_OPEN= "$CBM/jarvis-agents" talk leads --terminal >/dev/null
check "...--terminal still opens the terminal" "grep -q 'open -a Terminal .*\\.command' '$FAKE_STATE/misc.log' && ! grep -q 'agent-chat' '$FAKE_STATE/misc.log'"
rm -rf "$HC/Applications/Jarvis Chat.app" "$HC/.local/state/jarvis/term"
: > "$FAKE_STATE/hs.verbs"
MC "$CBM/jarvis-agents" open leads >/dev/null
check "open shows the report in the reading window (mdview)" "waitfor \"grep -q '^\\[\\\"reader\\\".*Daily leads: last report' '$FAKE_STATE/hs.verbs'\""
pkill -f "mdview $(realpath "$LJM/result.md")" 2>/dev/null
check "ask on a Mac: a quick reply through jarvis-claude, and the chat is kept" "[ \"\$(MC '$CBM/jarvis-agents' ask leads 'How did it go?')\" = ok ] && [ \"\$(MC '$CBM/jarvis-agents' chat leads --json | jq '.messages | length')\" = 2 ]"
MC "$CBM/jarvis-agents" review --wait > "$T/review-mac.out" 2>&1; rc=$?
check "the review runs on a Mac as a read-only jarvis-do job (nothing to suggest from the fake Claude)" "[ $rc = 0 ] && grep -q 'No new suggestions' '$T/review-mac.out' && jq -e '.running == false and .job != null' '$HC/.local/share/jarvis/agents-view/review.json' >/dev/null && jq -e '.opts | index(\"--read-only\") != null and index(\"--no-send\") != null' \"$HC/.local/share/jarvis/jobs/\$(jq -r .job '$HC/.local/share/jarvis/agents-view/review.json')/job.json\" >/dev/null"

# ---- "jarvis agents" (the menu's Show All Agents… and the voice run it with nothing to print to) always shows something:
# Jarvis Chat on its Agents tab when the app knows --view, an older Jarvis Chat opened with a note, else the list
AL=$HC/.local/state/jarvis/agents-list.md; APPC="$HC/Applications/Jarvis Chat.app/Contents/MacOS"
: > "$FAKE_STATE/hs.verbs"; : > "$FAKE_STATE/misc.log"
MC "$CBM/jarvis" agents < /dev/null > "$T/ja-none.out" 2>&1; rc=$?
check "Mac, no Jarvis Chat: jarvis agents puts the list in the reading window (nothing printed into nothing)" "[ $rc = 0 ] && grep -qx '# Your Agents' '$AL' && grep -q 'Daily leads' '$AL' && waitfor \"grep -q '^\\[\\\"reader\\\".*Your Agents' '$FAKE_STATE/hs.verbs'\" && [ ! -s '$T/ja-none.out' ]"
pkill -f "mdview $(realpath "$AL")" 2>/dev/null
mkdir -p "$APPC"; printf 'binary\0runs jarvis-crew list --json\0' > "$APPC/jarvis-chat"   # the Jarvis Chat before --view
: > "$FAKE_STATE/hs.verbs"; : > "$FAKE_STATE/misc.log"
MC "$CBM/jarvis" agents < /dev/null > /dev/null 2>&1
check "Mac, a Jarvis Chat from before --view: opened as it is, and the island says to open its Agents tab" "grep -qx 'open -a Jarvis Chat' '$FAKE_STATE/misc.log' && ! grep -q -- '--view' '$FAKE_STATE/misc.log' && grep -q '^\\[\"hud\",\"say\",\"Your agents are in Jarvis Chat.s Agents tab. Run jarvis apps' '$FAKE_STATE/hs.verbs'"
printf 'binary\0open the chat\0' > "$APPC/jarvis-chat"; rm -f "$AL"   # an older one still, with no Agents view at all
: > "$FAKE_STATE/misc.log"; MC "$CBM/jarvis" agents < /dev/null > /dev/null 2>&1
check "Mac, a Jarvis Chat with no Agents view: the list in the reading window, with a line to get the new app" "[ ! -s '$FAKE_STATE/misc.log' ] && grep -q 'Daily leads' '$AL' && grep -q 'Run jarvis apps to see them in Jarvis Chat.s Agents tab' '$AL'"
pkill -f "mdview $(realpath "$AL")" 2>/dev/null
printf 'binary\0--view VIEW  open on one of the views\0' > "$APPC/jarvis-chat"
: > "$FAKE_STATE/misc.log"; MC "$CBM/jarvis" agents < /dev/null > /dev/null 2>&1
check "Mac, a Jarvis Chat that knows --view: it opens on the Agents tab" "grep -qx 'open -n -a Jarvis Chat --args --view agents' '$FAKE_STATE/misc.log'"
rm -rf "$HC/Applications"

# Linux: the same cases, with stand-ins for the app, uwsm-app, notify-send and mdview
FL=$T/fake-launch; HLJ=$T/home-launch; mkdir -p "$FL/new" "$FL/old" "$FL/none" "$HLJ"
for c in uwsm-app notify-send mdview; do printf '#!/bin/sh\necho "%s $*" >> "$FAKE_STATE/launch.log"\n' "$c" > "$FL/$c"; chmod +x "$FL/$c"; done
printf '#!/bin/sh\necho "Daily leads  [ok]  (leads)"\n' > "$FL/jarvis-agents"; chmod +x "$FL/jarvis-agents"
printf '#!/bin/sh\n[ "$1" = --help ] && echo "Usage: jarvis-chat [--view VIEW]"\nexit 0\n' > "$FL/new/jarvis-chat"
printf '#!/bin/sh\n# its Agents tab runs jarvis-crew\n[ "$1" = --help ] && echo "Usage: jarvis-chat"\nexit 0\n' > "$FL/old/jarvis-chat"
chmod +x "$FL/new/jarvis-chat" "$FL/old/jarvis-chat"
# this computer's own Jarvis Chat (e.g. /usr/bin/jarvis-chat on Omarchy) must not count as "installed": its folder is
# swapped for links to everything else in it
FPATH=""; mkdir -p "$FL/sys"; IFS=: read -ra _dirs <<<"$PATH"
for _d in "${_dirs[@]}"; do
  if [ -x "$_d/jarvis-chat" ]; then for _x in "$_d"/*; do [ "${_x##*/}" = jarvis-chat ] || ln -s "$_x" "$FL/sys/" 2>/dev/null; done
  else FPATH="$FPATH:$_d"; fi
done; FPATH="$FL/sys$FPATH"
LJ() { local d=$1; shift; env -u JARVIS_OS_OVERRIDE HOME="$HLJ" WAYLAND_DISPLAY=wayland-1 PATH="$FL/$d:$FL:$FPATH" FAKE_STATE="$FAKE_STATE" bash "$KIT/modules/core/home/.local/bin/jarvis" "$@" < /dev/null; }
: > "$FAKE_STATE/launch.log"; LJ new agents > /dev/null 2>&1
check "Linux, a Jarvis Chat that knows --view (its --help says so): opened on the Agents tab" "waitfor \"grep -qx 'uwsm-app -- jarvis-chat --view agents' '$FAKE_STATE/launch.log'\""
: > "$FAKE_STATE/launch.log"; LJ old agents > /dev/null 2>&1
check "Linux, a Jarvis Chat from before --view: opened as it is, with a note to open its Agents tab" "waitfor \"grep -qx 'uwsm-app -- jarvis-chat' '$FAKE_STATE/launch.log'\" && grep -q \"notify-send -a Jarvis Your agents Your agents are in Jarvis Chat's Agents tab\" '$FAKE_STATE/launch.log'"
: > "$FAKE_STATE/launch.log"; LJ none agents > "$T/ja-linux.out" 2>&1
check "Linux, no Jarvis Chat, from a key or the voice: the list in a reading window" "waitfor \"grep -q 'mdview $HLJ/.local/state/jarvis/agents-list.md' '$FAKE_STATE/launch.log'\" && grep -q 'Daily leads' '$HLJ/.local/state/jarvis/agents-list.md' && [ ! -s '$T/ja-linux.out' ]"
# a summary line of only backticks, or with < and &, stays text: the list is an indented code block (mdview renders
# with cmark-gfm --unsafe, so a fence it closes early would let the rest through as HTML)
odd_list() { printf '#!/bin/sh\nprintf "Daily leads  [ok]  (leads)\\n\\140\\140\\140\\n<img src=x onerror=alert(1)> & more\\n\\n  last line\\n"\n' > "$1"; chmod +x "$1"; }
fenced_ok() { python3 - "$1" "$2" <<'PY'
import sys
lines = open(sys.argv[1]).read().split("\n")
assert lines[0] == sys.argv[2] and lines[1] == "", lines[:2]
body = lines[2:]
while body and body[-1] == "": body.pop()
assert body == ["    Daily leads  [ok]  (leads)", "    ```", "    <img src=x onerror=alert(1)> & more", "    ", "      last line"], body
PY
}
mkdir -p "$FL/odd"; odd_list "$FL/odd/jarvis-agents"; rm -f "$HLJ/.local/state/jarvis/agents-list.md"
LJ odd agents > /dev/null 2>&1
check "Linux: the list window shows the list as an indented code block, so backticks, < and & in it stay text" "waitfor \"[ -s '$HLJ/.local/state/jarvis/agents-list.md' ]\" && fenced_ok '$HLJ/.local/state/jarvis/agents-list.md' '# Your agents'"
HMJ=$T/home-mlaunch; mkdir -p "$HMJ/.local/bin"; odd_list "$HMJ/.local/bin/jarvis-agents"
printf '#!/bin/sh\necho "mdview $*" >> "$FAKE_STATE/launch.log"\n' > "$HMJ/.local/bin/mdview"; chmod +x "$HMJ/.local/bin/mdview"
env HOME="$HMJ" JARVIS_OS_OVERRIDE=Darwin FAKE_STATE="$FAKE_STATE" bash "$KIT/modules/mac/home/.local/bin/jarvis" agents < /dev/null > /dev/null 2>&1
check "Mac: the same for the reading window" "fenced_ok '$HMJ/.local/state/jarvis/agents-list.md' '# Your Agents'"
check "Linux, no desktop (no WAYLAND_DISPLAY): the list is printed" "env -u JARVIS_OS_OVERRIDE -u WAYLAND_DISPLAY HOME='$HLJ' PATH='$FL/none:$FL:$PATH' bash '$KIT/modules/core/home/.local/bin/jarvis' agents < /dev/null | grep -q 'Daily leads'"

# ---- the voice lines for your scheduled agents: each catches what it should, and a request about product agents' work
# (their pull requests, their code) goes on to Claude. voice-command's own cleaning and loop, first match wins.
fastcmd() {
  local lc clean re cmd said
  lc=$(tr '[:upper:]' '[:lower:]' <<<"$2"); clean="${lc//[^a-z0-9 ]/}"; clean="${clean#hey jarvis }"; clean="${clean#jarvis }"
  while IFS=$'\t' read -r re cmd said; do
    [[ -z "$re" || "$re" == \#* ]] && continue
    if [[ "$clean" =~ $re ]]; then printf '%s\n' "$cmd"; return; fi
  done < "$1"
  echo CLAUDE
}
PHRASES=$(cat <<'EOF'
say|How are my agents doing?
say|Hey Jarvis, how are my scheduled agents doing
say|Anything new from my agents?
claude|How are my agents doing on the site pull request?
open|Show me my agents
open|Jarvis, open my agents.
open|open the agents tab
open|What's the leads agent doing?
claude|show me my agents pull requests
claude|What's the site agent doing about the footer bug?
review|Review my agents
review|Hey Jarvis, can you review my agents?
review|please review all my scheduled agents
review|do you have any suggestions for my agents
claude|Review my agents' pull requests
claude|Can you review my agents' code for bugs?
claude|any suggestions for my agents code
hud|agents theme HUD
hud|HUD look for my agents
plain|plain theme for the agents
claude|the hud look for my agents is too dark
open|switch on the leads agent
open|turn the leads agent back on
claude|turn on the site agent's notifications for pull requests
EOF
)
for FT in "$KIT/modules/core/home/.config/voice-command/fast.tsv" "$KIT/modules/mac/home/.config/voice-command/fast.tsv"; do
  bad=""
  while IFS='|' read -r want phrase; do
    got=$(fastcmd "$FT" "$phrase")
    case $want in
      say) [[ $got == *"jarvis-agents say"* ]] ;; open) [ "$got" = "jarvis agents" ] ;; review) [ "$got" = "jarvis-agents review" ] ;;
      hud) [ "$got" = "jarvis-agents settings theme hud" ] ;; plain) [ "$got" = "jarvis-agents settings theme plain" ] ;; claude) [ "$got" = CLAUDE ] ;;
    esac || bad+="[$want] $phrase -> $got; "
  done <<<"$PHRASES"
  printf '%s' "$bad" > "$T/voice-bad"
  check "voice (${FT#"$KIT"/modules/}): the agents lines catch their phrases; product agents' pull requests and code go to Claude" "[ ! -s '$T/voice-bad' ]"
  [ -n "$bad" ] && echo "    $bad"
done

# ---- a job that may write (a --no-send job) writes in its own folder, which is also the folder jarvis-do calls
# jarvis-notify --file <job>/result.md --action editor from. Open Report runs mdview, whose Python (python3 -c) would
# look for its modules in the current folder first: a json.py or base64.py the job left there must not run.
EJ=$HC/.local/share/jarvis/jobs/1201-110000-9; EB=$T/mdbin-e; mkdir -p "$EJ" "$EB"
printf '# Report\nTwo shops.\n' > "$EJ/result.md"; printf 'PNG' > "$EJ/chart.png"
for m in json base64 mimetypes re os; do echo "open('$T/planted-ran', 'a').write('$m\n')" > "$EJ/$m.py"; done
printf '%s\n' '#!/bin/bash' "echo '<p><img src=\"chart.png\" alt=\"chart\" /></p>'" > "$EB/cmark-gfm"; chmod +x "$EB/cmark-gfm"
rm -f "$T/planted-ran" "$HC"/Library/Caches/jarvis-mdview/*.html; : > "$FAKE_STATE/hs.verbs"
ls "$HC/.local/state/jarvis/notify/"*.json 2>/dev/null | xargs -r rm -f
( cd "$EJ" && MC env PATH="$EB:$FAKEC:$FAKE:$PATH" JARVIS_NOTIFIER=desktop "$CBM/jarvis-notify" --title "Job done" --file result.md --action editor --source do:test "The job is done." ) >/dev/null 2>&1
waitfor "ls '$HC'/.local/state/jarvis/notify/*.json"
enid=$(MC "$CBM/jarvis-needs" list --json 2>/dev/null | jq -r '[.items[] | select(.kind=="notify")][0].id // empty')
[ -n "$enid" ] && MC "$CBM/jarvis-needs" act "$enid" open >/dev/null 2>&1
check "Open Report on a job's report: the reading window opens it, its picture inside the page" "[ -n '$enid' ] && waitfor \"grep -q 'data:image/png;base64,UE5H' '$HC'/Library/Caches/jarvis-mdview/*.html\" && waitfor \"grep -q '^\\[\\\"reader\\\"' '$FAKE_STATE/hs.verbs'\""
check "...and no Python module the job left in its folder ran (jarvis-notify works from /, mdview runs python3 -I)" "[ ! -e '$T/planted-ran' ]"
pkill -f "mdview $EJ/result.md" 2>/dev/null
rm -f "$HC"/Library/Caches/jarvis-mdview/*.html
( cd "$EJ" && MC env PATH="$EB:$FAKEC:$FAKE:$PATH" "$CBM/mdview" result.md ) >/dev/null 2>&1; pkill -f "mdview result.md" 2>/dev/null
check "mdview started from inside a job's folder still imports nothing from it" "grep -q 'data:image/png;base64,UE5H' '$HC'/Library/Caches/jarvis-mdview/*.html && [ ! -e '$T/planted-ran' ]"
check "every kit script that runs python3 -c runs it isolated (-I), or from / where -I would hide a PyYAML installed with pip --user" "! grep -rnE 'python3( -[A-HJ-Z])* -c ' '$KIT/modules' '$KIT/bin' '$KIT/lib' '$KIT/install.sh' '$KIT/install-mac.sh' | grep -v -- '-I ' && grep -q 'pyyaml) (cd / && ' '$KIT/lib/common.sh'"
# doctor asks whether PyYAML is there from /, so a yaml.py in the folder it is run from neither answers nor runs
echo '{}' > "$HC/.config/jarvis/parity.json"; echo "open('$T/planted-ran', 'a').write('yaml\n')" > "$EJ/yaml.py"
( cd "$EJ" && MC "$CBM/jarvis-kit" doctor ) > "$T/doctor-yaml3.log" 2>&1
check "doctor's PyYAML check, run from a folder with a yaml.py in it, doesn't import that file" "[ ! -e '$T/planted-ran' ]"
rm -f "$EJ"/*.py

# ---- the parity check: nothing configured, nothing needed (not even PyYAML); configured without PyYAML, it says how
# to install it on each system. A yaml.py that fails to import stands in for a python3 without PyYAML.
mkdir -p "$T/noyaml"; echo 'raise ImportError("no PyYAML here")' > "$T/noyaml/yaml.py"
rm -f "$HC/.config/jarvis/parity.json"
MC env PYTHONPATH="$T/noyaml" "$CBM/jarvis-parity-daily" > "$T/parity0.out" 2>&1; prc0=$?
echo '{}' > "$HC/.config/jarvis/parity.json"
MC env PYTHONPATH="$T/noyaml" "$CBM/jarvis-parity-daily" > "$T/parity1.out" 2>&1; prc1=$?
rm -f "$HC/.config/jarvis/parity.json"
check "parity check, nothing configured and no PyYAML: does nothing, quietly, and doesn't fail (it runs every day)" "[ $prc0 = 0 ] && [ ! -s '$T/parity0.out' ]"
check "...configured and no PyYAML: says how to install it on a Mac and on Linux" "[ $prc1 != 0 ] && grep -q 'needs PyYAML' '$T/parity1.out' && grep -q 'Mac: brew install pyyaml' '$T/parity1.out' && grep -q 'Linux: sudo pacman -S python-yaml' '$T/parity1.out'"
env -u JARVIS_OS_OVERRIDE HOME="$T/home-parity-linux" PYTHONPATH="$T/noyaml" python3 "$KIT/modules/work/home/.local/bin/jarvis-parity-daily" > "$T/parity2.out" 2>&1; prc2=$?
check "...and on Linux the same: nothing configured, nothing to do, whether PyYAML is there or not" "[ $prc2 = 0 ] && [ ! -s '$T/parity2.out' ]"
rm -rf "$T/noyaml"
