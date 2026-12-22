#!/usr/bin/env bash
# tests/windows.sh — Jarvis for Windows, run on Windows in Git Bash.
#
# Installs into a throwaway HOME, with a stand-in for Claude Code (no Claude call is made, nothing is billed). Nothing
# touches your real home: no scheduled task is registered (JARVIS_WIN_TASKS=off, and a throwaway HOME never registers
# any), no toast is shown, nothing is spoken or opened, and your own ~/.claude is checked to be byte-for-byte the same
# afterwards. It proves: what gets installed and what is left out (and that PARITY.tsv and skip agree); the scripts
# start through the Windows launchers; the stand-ins for the Linux commands (flock, ps, pgrep, python3, uuidgen,
# notify-send); every unit file in the kit turned into a Task Scheduler task, with the right triggers; the task runner;
# the Needs-you list, notification buttons and approvals; a background job, the morning brief and the pause switch
# end to end (these need jq); and uninstall.
# What it can't prove: what Task Scheduler itself accepts and runs at the set times (that needs a real install, with
# your yes), toasts and the voice as you see and hear them. docs/WINDOWS.md lists those checks.
#
#   tests/windows.sh            run everything
#   JARVIS_TEST_KEEP=1 ...      keep the throwaway folder (its path is printed)
#   JQ_DIR=<folder with jq.exe> use that jq (the job tests are skipped when there is none)
set -uo pipefail
# A Claude home of yours named in this terminal (CLAUDE_CONFIG_DIR) is never used here: everything runs in the throwaway HOME
unset CLAUDE_CONFIG_DIR
# Everything here is a team install, as every install was before the choice existed (see docs/OUTSIDE-INSTALL.md).
export JARVIS_TEAM=1
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) ;; *) echo "tests/windows.sh runs on Windows, in Git Bash"; exit 0 ;; esac
KIT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/jarvis-win-test.XXXXXX"); H=$T/home; FAKE=$T/fake; mkdir -p "$H" "$FAKE"
# At the end, stop what the tests left running from the throwaway folder (a notification with buttons waits up to six
# hours for an answer nobody gives here, and Windows won't delete a folder a process still has a file open in)
leftovers() { ps -ef | grep -F "${T##*/}" | grep -v grep | awk '{print $2}'; }
cleanup() {
  local p; for p in $(leftovers); do [ "$p" != $$ ] && kill "$p" 2>/dev/null; done
  [ -n "${JARVIS_TEST_KEEP:-}" ] && echo "kept: $T" || { sleep 1; rm -rf "${T:?}"; }
}
trap cleanup EXIT
pass=0; fail=0; skip=0
check() { if eval "$2" >/dev/null 2>&1; then pass=$((pass+1)); echo "  PASS $1"; else fail=$((fail+1)); echo "  FAIL $1"; fi; }
skipped() { skip=$((skip+1)); echo "  SKIP $1"; }
waitfor() { local _i; for _i in $(seq 60); do eval "$1" >/dev/null 2>&1 && return 0; sleep 0.25; done; return 1; }   # up to 15 s
B=$H/.local/bin; WS=$H/.local/share/jarvis/windows; ST=$H/.local/state/jarvis

# your real profile's Claude settings: must be exactly the same at the end
REAL=$(cygpath -u "$(cygpath -F 40)")
real_sums() { for f in "$REAL/.claude/settings.json" "$REAL/.claude/CLAUDE.md"; do [ -f "$f" ] && sha256sum "$f"; done; }
REAL_BEFORE=$(real_sums)
TASKS_BEFORE=$(schtasks.exe //Query //FO CSV //NH 2>/dev/null | grep -ci '\\Jarvis\\' || true)

# ---------------------------------------------------------------- a stand-in for Claude Code
cat > "$FAKE/claude" <<'EOF'
#!/bin/bash
# logs how it was called; answers by what the prompt looks like
in=""; [ -t 0 ] || in=$(cat)
{ echo "ARGS $*"; echo "STDIN ${in:0:200}"; echo "CCD ${CLAUDE_CONFIG_DIR:-}"; echo "CWD $PWD"; } >> "${FAKE_STATE:?}/claude.log"
all="$* $in"
case $all in
  *"Hub card"*) sleep 600 ;;   # an agent-loop build: runs until the loop stops it
  *"auth status"*) echo '{"loggedIn": true}'; exit 0 ;;
  *"delegated job"*) res=$'SPOKEN: The job is done, sir.\n---\n# Report\nAll good.' ;;
  *"===MD==="*|*"morning brief"*|*"Morning brief"*) res=$'Good morning. Two things today.\n===MD===\n# Brief\n## Today\'s three\n- one\n===TASKS===\nReview the release notes today | x' ;;
  *) res="ok" ;;
esac
if [[ " $* " == *" --output-format json "* || " $* " == *" --output-format=json "* ]]; then
  jq -cn --arg r "$res" '{type:"result", subtype:"success", is_error:false, result:$r, total_cost_usd:0.001, duration_ms:5, usage:{input_tokens:1, output_tokens:1}, modelUsage:{"claude-haiku-5-5":{}}}'
else printf '%s\n' "$res"; fi
EOF
chmod +x "$FAKE/claude"
[ -n "${JQ_DIR:-}" ] && PATH="$(cygpath -u "$JQ_DIR"):$PATH"
export PATH="$FAKE:$PATH" FAKE_STATE=$T JARVIS_WIN_TASKS=off JARVIS_WIN_NO_TOAST=1 JARVIS_WIN_SILENT=1 JARVIS_WIN_NO_OPEN=1 JARVIS_WIN_NO_CLIP=1
HAVE_JQ=0; command -v jq >/dev/null 2>&1 && HAVE_JQ=1
W() { env HOME="$H" "$@"; }

echo "== 1. install into a throwaway HOME"
W bash "$KIT/install.sh" --yes --no-setup-voice --name Sam --modules core,agents,work,self > "$T/install.log" 2>&1
check "install.sh finishes" "grep -q 'Done. Backups and the manifest' '$T/install.log'"
check "...core, agents, work, self and the windows module" "grep -q 'Modules: core agents work self windows' '$T/install.log'"
check "...a test HOME: files only, no scheduled tasks" "grep -q \"isn't your login home: files only\" '$T/install.log' && [ ! -e '$WS/../../../state/jarvis/windows/tasks/schtasks.log' ]"
check "where the kit came from is a C:/ path, which Windows Python can read (never /c/...)" "! grep -q '^KIT_[A-Z_]*=/' '$H/.local/share/jarvis-kit/source'"
check "kit.env says Windows" "grep -qx 'JARVIS_OS=\"windows\"' '$H/.config/jarvis/kit.env'"
check "the real Python is remembered (not the Store placeholder)" "[ -x \"\$(cat '$H/.config/jarvis/windows-python')\" ] && ! grep -q WindowsApps '$H/.config/jarvis/windows-python'"
check "bash scripts start through jrun" "head -1 '$B/jarvis-do' | grep -qx '#!/bin/bash $WS/jrun'"
check "python scripts start through jrun-py" "head -1 '$B/jarvis-needs' | grep -qx '#!/bin/bash $WS/jrun-py'"
check "the Windows versions replace the Linux ones (say, mdview, jarvis-locked)" "grep -q System.Speech '$B/say' && grep -q LogonUI '$B/jarvis-locked' && grep -q 'default browser' '$B/mdview'"
check "Needs you, approvals and the Claude Code hooks come from the Mac module" "[ -x '$B/jarvis-needs' ] && [ -x '$B/jarvis-approve' ] && [ -x '$B/jarvis-session-hook' ] && [ -f '$H/.local/share/jarvis/mac/claude-hooks.py' ]"
check "nothing Omarchy-only is installed (the HUD plugins, crash fixer, Omarchy's voice shortcuts, Hyprland keys)" "[ ! -e '$B/jarvis-crashfix' ] && [ ! -e '$H/.config/voice-command/shortcuts.md' ] && [ ! -d '$H/.config/omarchy' ] && [ ! -d '$H/.config/hypr' ]"
check "the units Windows runs are installed; the skipped ones aren't" "[ -f '$H/.config/systemd/user/jarvis-eod.timer' ] && [ -f '$H/.config/systemd/user/brief-watch.service' ] && [ ! -e '$H/.config/systemd/user/jarvis-nudge.service' ] && [ ! -e '$H/.config/systemd/user/jarvis-kit-update.timer' ]"
check "the enable list names only units Windows runs" "grep -q 'enable --now brief-watch.service jarvis-trust.path jarvis-trust.timer jarvis-return.service jarvis-eod.timer jarvis-afternoon.timer jarvis-meetings.service jarvis-meetings-refresh.timer jarvis-night.timer jarvis-self-timeline.service jarvis-self-report.timer jarvis-autonomy-report.timer jarvis-personal.timer jarvis-talkkey.service\$' '$T/install.log'"
check "the hooks went into this HOME's Claude settings" "grep -q jarvis-session-hook '$H/.claude/settings.json' && grep -q jarvis-permission-hook '$H/.claude/settings.json'"
check "the kit rules are linked in this HOME's CLAUDE.md" "grep -q '@~/.config/jarvis/kit-rules.md' '$H/.claude/CLAUDE.md'"
W bash "$KIT/install.sh" --yes --no-setup-voice --name Sam --modules core,desktop > "$T/install-desktop.log" 2>&1
check "the desktop module (Hyprland) is refused on Windows, with the reason" "grep -q \"the desktop module isn't for Windows\" '$T/install-desktop.log'"

echo "== 2. PARITY.tsv and skip agree"
P=$KIT/modules/windows/PARITY.tsv
missing=""; for m in core agents work self; do for f in "$KIT"/modules/$m/home/.local/bin/*; do
  n=$(basename "$f"); awk -F'\t' -v m="$m" -v n="$n" '$1==m && $2==n {f=1} END {exit !f}' "$P" || missing="$missing $m/$n"; done; done
check "every script of core, agents, work and self has a line${missing:+ (missing:$missing)}" "[ -z '$missing' ]"
bad=""; while IFS=$'\t' read -r m n c _; do
  case $m in ''|\#*) continue ;; esac
  case $m in core|agents|work|self) ;; *) continue ;; esac
  case $c in
    skipped|later) [ -e "$B/$n" ] && bad="$bad $n(installed)" ;;
    ported) [ -f "$KIT/modules/windows/home/.local/bin/$n" ] || [ -f "$KIT/modules/windows/home-$m/.local/bin/$n" ] || bad="$bad $n(no port)"; [ -e "$B/$n" ] || bad="$bad $n(not installed)" ;;
    shared) [ -e "$B/$n" ] || bad="$bad $n(not installed)" ;;
    *) bad="$bad $n(class $c)" ;;
  esac
done < "$P"
check "core, agents, work, self: skipped/later are not installed, ported and shared are${bad:+ (wrong:$bad)}" "[ -z '$bad' ]"

echo "== 3. the stand-ins"
E() { env HOME="$H" bash -c ". '$WS/env.sh'; $1"; }
check "python3 is the real Python, with HOME as its home" "[ \"\$(E 'python3 -c \"import pathlib; print(pathlib.Path.home())\"')\" = \"\$(cygpath -w '$H')\" ]"
E 'sleep 30 & echo $! > '"'$T/sleep.pid'"'; cat /proc/$!/winpid > '"'$T/sleep.winpid'"'; disown' ; sp=$(cat "$T/sleep.pid")
E "python3 -c 'import os; os.kill(int(open(r\"$(cygpath -w "$T/sleep.winpid")\").read()), 0)'"
check "os.kill(pid, 0) only asks (on Windows Python it would kill the process)" "kill -0 $sp"
E "python3 -c 'import os,sys; os.kill(4000000, 0)'" 2>/dev/null; check "...and says when it is gone" "[ \$? -ne 0 ]"
check "ps -o args= -p reads the command line" "E 'ps -o args= -p $sp' | grep -qx 'sleep 30'"
check "pgrep -f and pgrep -x find it" "E 'pgrep -f \"^sleep 30\$\"' | grep -qx $sp && E 'pgrep -x sleep' | grep -qx $sp"
kill "$sp" 2>/dev/null
L=$T/x.lock
E "flock '$L' sleep 2" & sleep 0.6
check "flock FILE CMD holds the lock while CMD runs (-n then fails)" "! E \"flock -n '$L' true\""
wait; check "...and lets go after" "E \"flock -n '$L' true\""
E "exec 8>'$L'; flock -n 8; sleep 2" & sleep 0.8
check "flock FD: a second shell can't take it" "! E \"exec 8>'$L'; flock -n 8\""
wait; check "...and takes it once the owner has gone" "E \"exec 8>'$L'; flock -w 3 8\""
check "uuidgen gives a UUID" "E uuidgen | grep -Eq '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-'"
E "notify-send -a Jarvis 'Hello ✅' 'a body'"
check "notify-send writes the notification down (UTF-8 kept)" "grep -q 'Hello ✅' '$ST/windows/notified.log'"
E "'$B/say' 'Good morning, sir.'"
check "say: what was said is written down (nothing spoken in the tests)" "grep -q 'Good morning, sir.' '$ST/windows/said.log'"
check "jarvis-locked answers (LogonUI.exe check runs)" "E \"'$B/jarvis-locked'; [ \\\$? -le 1 ]\""
printf '# Title\n\nSome *text*\n' > "$T/r.md"; E "'$B/mdview' '$T/r.md' 'A report'"
check "mdview makes a reading page and opens it" "grep -q '<title>A report</title>' '$ST/windows/view/r.html' && grep -q 'r.html' '$ST/windows/opened.log'"

echo "== 4. unit files → Task Scheduler tasks"
WT() { E "python3 \"\$(cygpath -w '$WS/wintasks.py')\" $*"; }
check "a test HOME is never live (no task can be registered from it)" "! WT live"
mkdir -p "$H/.config/systemd/user"; cp -n "$KIT"/modules/*/home/.config/systemd/user/*.{timer,service,path} "$H/.config/systemd/user/" 2>/dev/null
bad=""; n=0
for f in "$KIT"/modules/*/home/.config/systemd/user/*.timer "$KIT"/modules/*/home/.config/systemd/user/*.path; do
  u=$(basename "$f"); n=$((n+1))
  WT xml "$u" > "$T/$u.xml" 2>"$T/$u.err" || { bad="$bad $u"; continue; }
  E "python3 -c 'import sys, xml.dom.minidom as m; m.parseString(open(sys.argv[1], encoding=\"utf-8\").read().replace(\"encoding=\\\"UTF-16\\\"\", \"\"))' \"\$(cygpath -w '$T/$u.xml')\"" || bad="$bad $u(xml)"
done
check "all $n timers and watched folders in the kit become a well-formed task${bad:+ (failed:$bad)}" "[ -z '$bad' ]"
check "jarvis-eod.timer: weekdays at 18:00, at most 4 hours" "grep -q '<StartBoundary>2026-01-01T18:00:00</StartBoundary>' '$T/jarvis-eod.timer.xml' && grep -q '<Monday /><Tuesday /><Wednesday /><Thursday /><Friday /></DaysOfWeek>' '$T/jarvis-eod.timer.xml' && grep -q '<ExecutionTimeLimit>PT4H</ExecutionTimeLimit>' '$T/jarvis-eod.timer.xml'"
check "jarvis-afternoon.timer: every day at 15:00" "grep -q 'T15:00:00</StartBoundary><Enabled>true</Enabled><ScheduleByDay>' '$T/jarvis-afternoon.timer.xml'"
check "jarvis-trust.timer: at logon after 30 s, then every 30 min" "grep -q '<LogonTrigger><Repetition><Interval>PT30M</Interval>' '$T/jarvis-trust.timer.xml' && grep -q '<Delay>PT30S</Delay>' '$T/jarvis-trust.timer.xml'"
check "jarvis-trust.path: its own task that watches the folders" "grep -q '<URI>\\\\Jarvis\\\\jarvis-trust-watch</URI>' '$T/jarvis-trust.path.xml' && grep -q 'wintasks.py&quot;\\? watch jarvis-trust\\|wintasks.py\" watch jarvis-trust' '$T/jarvis-trust.path.xml'"
check "every 5 minutes (*:0/5) is one trigger repeating every 5 min" "[ \"\$(grep -o '<CalendarTrigger>' '$T/jarvis-personal.timer.xml' | wc -l)\" = 1 ] && grep -q '<Interval>PT5M</Interval>' '$T/jarvis-personal.timer.xml'"
check "a range of hours (Mon..Fri 07..19:05) is one trigger per hour" "[ \"\$(grep -o '<CalendarTrigger>' '$T/jarvis-meetings-refresh.timer.xml' | wc -l)\" = 13 ]"
check "Persistent=true runs a missed start when the PC is back (StartWhenAvailable)" "grep -q '<StartWhenAvailable>true' '$T/jarvis-night.timer.xml'"
check "a task runs pythonw (no window) for this user only, without admin" "grep -q 'pythonw.exe</Command>' '$T/jarvis-eod.timer.xml' && grep -q '<LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel>' '$T/jarvis-eod.timer.xml'"
E "systemctl --user enable jarvis-eod.timer"
check "systemctl enable: on the list, the task written, Task Scheduler only written down" "E 'systemctl --user is-enabled --quiet jarvis-eod.timer' && [ -f '$ST/windows/tasks/jarvis-eod.xml' ] && grep -q 'schtasks /Create /F /TN \\\\Jarvis\\\\jarvis-eod /XML' '$ST/windows/tasks/schtasks.log'"
E "systemctl --user disable jarvis-eod.timer"
check "systemctl disable: off the list, the task deleted (written down)" "! E 'systemctl --user is-enabled --quiet jarvis-eod.timer' && [ ! -f '$ST/windows/tasks/jarvis-eod.xml' ] && grep -q 'schtasks /Delete /F /TN \\\\Jarvis\\\\jarvis-eod' '$ST/windows/tasks/schtasks.log'"

echo "== 5. the task runner"
U=$H/.config/systemd/user
printf '[Unit]\nDescription=t\n[Service]\nType=oneshot\nExecStart=%%h/.local/bin/jarvis-log wintest "ran by the runner"\n' > "$U/jarvis-wintest.service"
E "systemctl --user start jarvis-wintest.service"
check "systemctl start runs the service in the background, through Git Bash, and logs it" "waitfor \"grep -q 'exit 0' '$ST/logs/jarvis-wintest.log'\" && grep -q 'ran by the runner' '$ST/events.tsv'"
printf '[Unit]\nDescription=t\n[Service]\nExecStart=/usr/bin/sleep 60\n[Install]\nWantedBy=default.target\n' > "$U/jarvis-winsleep.service"
E "systemctl --user start jarvis-winsleep.service"
check "a long-running service is active while it runs" "waitfor \"E 'systemctl --user is-active --quiet jarvis-winsleep.service'\""
E "systemctl --user stop jarvis-winsleep.service"
check "...and stop ends it (and what it started)" "waitfor \"! E 'systemctl --user is-active --quiet jarvis-winsleep.service'\" && ! E 'pgrep -f \"^/usr/bin/sleep 60\"'"
printf '[Unit]\nDescription=t\n[Service]\nType=oneshot\nExecStart=/usr/bin/bash -c "echo once >> %%h/restarts; exit 3"\nRestart=on-failure\nRestartSec=1\n' > "$U/jarvis-winfail.service"
E "systemctl --user start jarvis-winfail.service"
check "Restart=on-failure starts it again" "waitfor \"[ \\\$(wc -l < '$H/restarts' 2>/dev/null || echo 0) -ge 2 ]\""
E "systemctl --user stop jarvis-winfail.service"
E "systemd-run --user --unit=jarvis-oneoff --on-active=1s '$B/jarvis-log' oneoff 'later, detached'"
check "systemd-run --on-active runs it later, detached" "waitfor \"grep -q 'later, detached' '$ST/events.tsv'\""

echo "== 6. Needs you"
E "'$B/jarvis-needs' add --kind decision --title 'Pick the release date' --detail 'Friday or Monday' --source test" >/dev/null
check "an item goes on the list" "E \"'$B/jarvis-needs' list\" | grep -q 'Pick the release date'"
( E "notify-send -a Jarvis -t 20000 -A yes=Yes -A no=No 'Ship it?' 'the build is green'" > "$T/ans.txt" ) &
waitfor "E \"'$B/jarvis-needs' list --json\" | grep -q 'Ship it'"
nid=$(E "'$B/jarvis-needs' list --json" | E "python3 -c 'import json,sys; d=json.load(sys.stdin); d=d if isinstance(d,list) else d.get(\"items\",[]); print(next(i[\"id\"] for i in d if i.get(\"kind\")==\"notify\"))'")
E "'$B/jarvis-needs' act '$nid' yes" >/dev/null; wait
check "a notification with buttons waits on the list; the answer comes back to notify-send" "[ \"\$(cat '$T/ans.txt')\" = yes ]"
( E "JARVIS_APPROVE_SLICE=20 '$B/jarvis-approve' 'Send the quote to Acme?'"; echo "rc=$?" ) > "$T/appr.txt" 2>&1 &
waitfor "E \"'$B/jarvis-needs' list --json\" | grep -q 'Send the quote'"
aid=$(E "'$B/jarvis-needs' list --json" | E "python3 -c 'import json,sys; d=json.load(sys.stdin); d=d if isinstance(d,list) else d.get(\"items\",[]); print(next(i[\"id\"] for i in d if i.get(\"kind\")==\"approval\"))'")
E "'$B/jarvis-needs' act '$aid' approve" >/dev/null; wait
check "jarvis-approve: Approve in Needs you is exit 0" "grep -q approved '$T/appr.txt' && grep -q 'rc=0' '$T/appr.txt'"

echo "== 6b. Claude Code sessions and the agents module"
check "the agents module, jarvis-term and the session list are installed" "[ -x '$B/jarvis-agent' ] && [ -x '$B/jarvis-recent' ] && [ -x '$B/jarvis-sessions' ] && grep -q 'Windows Terminal' '$B/jarvis-term' && grep -q 'Windows clipboard' '$B/jarvis-session'"
check "agents' Linux-only service drop-in isn't installed" "[ ! -e '$H/.config/systemd/user/service.d/jarvis-browser-cleanup.conf' ]"
# a Windows process id (not one of Git Bash's): Claude Code's claude.exe is one of those
sleep 60 & spid=$!; swin=$(cat /proc/$spid/winpid)
check "ps reads a process Git Bash doesn't know by its number (a Windows process id)" "[ \"\$(E 'ps -o comm= -p $swin')\" = sleep ] && E 'ps -o args= -p $swin' | grep -q 'sleep.exe\"\\? 60'"
check "...and its parent" "[ -n \"\$(E 'ps -o ppid= -p $swin')\" ]"
hook() { printf '%s' "$2" | E "CLAUDE_PID=$1 env -u CLAUDE_CODE_ENTRYPOINT '$B/jarvis-session-hook'"; }
SF=$H/.local/state/jarvis/sessions/w-11111111.json
hook "$swin" '{"session_id":"w-11111111","hook_event_name":"SessionStart","cwd":"'"$(cygpath -m "$T")"'"}'
check "the session hook writes the session down, with claude's Windows process id" "grep -q '\"pid\": $swin' '$SF'"
hook "$swin" '{"session_id":"w-11111111","hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"git push"}}'
check "a permission request makes it 'needs you'" "grep -q '\"state\": \"needs-you\"' '$SF' && grep -q 'git push' '$SF'"
check "jarvis-sessions lists it as live and waiting on you" "E \"JARVIS_NATIVE_SESSIONS=off '$B/jarvis-sessions' --json\" | grep -q '\"id\": \"w-11111111\".*\"state\": \"needs-you\".*\"live\": true'"
check "...and it shows in Needs you" "E \"JARVIS_NATIVE_SESSIONS=off '$B/jarvis-needs' list --json\" | grep -q 'session:w-11111111'"
E "JARVIS_NATIVE_SESSIONS=off '$B/jarvis-sessions' send w-11111111 'carry on'" > "$T/send.txt" 2>&1; rc=$?
check "a message to a session waiting on a question is refused (exit 2)" "[ $rc = 2 ]"
kill "$spid" 2>/dev/null; wait "$spid" 2>/dev/null
check "once claude's process has gone, the session is no longer live" "! E \"JARVIS_NATIVE_SESSIONS=off '$B/jarvis-sessions' --json\" | grep -q 'w-11111111' && [ ! -e '$SF' ]"
# a closed session with a transcript: open resumes it in a new terminal (written down, nothing opens)
mkdir -p "$H/.claude/projects/C--demo" "$T/demo"
printf '{"type":"summary","customTitle":"Billing fixes"}\n' > "$H/.claude/projects/C--demo/w-22222222.jsonl"
E "JARVIS_NATIVE_SESSIONS=off '$B/jarvis-sessions' open w-22222222" >/dev/null 2>&1
check "jarvis-sessions open: a closed session resumes in a new terminal" "grep -q 'Billing fixes' '$ST/windows/term.log' && grep 'Billing fixes' '$ST/windows/term.log' | grep -q 'claude --resume w-22222222'"
check "jarvis-term writes a launcher that runs it in Git Bash with Jarvis's PATH" "L=\$(ls -t '$ST/term/'*.sh | head -1) && grep -q 'windows/env.sh' \"\$L\" && grep -q '^exec env -u CLAUDE_CONFIG_DIR' \"\$L\" && bash -n \"\$L\""
check "jarvis-term focus: no such window is exit 1 (asked of Windows, nothing changes)" "! E \"'$B/jarvis-term' focus 'no window is called this 7f3a'\""
E "JARVIS_WIN_NO_CLIP=1 '$B/jarvis-session' send 'look at the billing tests'" > "$T/sess.txt" 2>&1
waitfor "grep -q \"Jarvis\" '$ST/windows/term.log' && grep -q 'claude --session-id' '$ST/windows/term.log'"
check "jarvis-session send, with no Jarvis session open: the text is copied and the session starts" "grep -q 'look at the billing tests' '$ST/windows/clip.log' && grep -q 'Ctrl+V' '$T/sess.txt' && grep -q 'claude --session-id' '$ST/windows/term.log'"
if [ "$HAVE_JQ" = 1 ]; then
  printf '{"demo":{"title":"Demo","product":"Demo","repo":"%s"}}\n' "$T/demo" > "$H/.config/jarvis/agents.json"
  check "jarvis-agent list shows the agent" "E \"'$B/jarvis-agent' list\" | grep -q Demo"
  E "'$B/jarvis-agent' open demo" >/dev/null 2>&1
  check "jarvis-agent open: the agent's session opens in a new terminal" "grep -P '\\tDemo\\t' '$ST/windows/term.log' | grep -q 'claude -n Demo --permission-mode auto'"
else
  skipped "jarvis-agent list/open: no jq on this PC"
fi
# The Agents view's cards (Jarvis Chat > Agents): jarvis-agents, a Python script with POSIX habits (it restarts itself
# isolated with posix.execv, locks with fcntl, reads os.uname, puts the home folder into paths and regexes).
E "'$B/jarvis-agents' list --json --fresh" > "$T/agents.json" 2> "$T/agents.err"; rc=$?
check "jarvis-agents list --json (the Agents view's cards) runs on Windows: its scheduled agents, as JSON" "[ $rc = 0 ] && grep -q '^  \"agents\": \\[' '$T/agents.json' && grep -q '\"unit\": \"jarvis-' '$T/agents.json'"
check "...their script paths keep the home folder whole (C:/..., never C:Users...)" "grep -q '\"script\": \"[A-Za-z]:/' '$T/agents.json' && ! grep -q '\"script\": \"[A-Za-z]:[A-Za-z]' '$T/agents.json'"
check "jarvis-agents suggestions --json runs too" "E \"'$B/jarvis-agents' suggestions --json\" | grep -q '\"items\"'"
cat > "$T/lock.py" <<'PYEOF'
import fcntl, subprocess, sys
path = sys.argv[1]
other = """import fcntl, sys
f = open(sys.argv[1], "a+")
try:
    fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB); print("got")
except BlockingIOError:
    print("busy")
f.write("x"); f.flush(); f.seek(0); print(f.read())"""
f = open(path, "a+")
fcntl.flock(f, fcntl.LOCK_EX)
held = subprocess.run([sys.executable, "-c", other, path], capture_output=True, text=True).stdout.split()
fcntl.flock(f, fcntl.LOCK_UN)
freed = subprocess.run([sys.executable, "-c", other, path], capture_output=True, text=True).stdout.split()
sys.exit(0 if held[:2] == ["busy", "x"] and freed[:2] == ["got", "xx"] else 1)
PYEOF
check "the kit's fcntl on Windows: a held flock makes another process wait (LOCK_NB: busy), the file stays readable and writable, unlocking frees it" "E \"'$WS/jrun-py' '$(cygpath -w "$T/lock.py")' '$(cygpath -w "$T/lockfile")'\""
# The Agents view's buttons (Jarvis Chat > Agents): each is a jarvis-agents command
E "'$B/jarvis-agents' enable eod" > "$T/ag-en.txt" 2>&1; rc=$?
check "Agents view: Switch On (jarvis-agents enable) works on Windows" "[ $rc = 0 ] && E \"'$B/jarvis-agents' list --json --fresh\" > '$T/ag-l1.json' && grep -A4 '\"id\": \"eod\"' '$T/ag-l1.json' | grep -c '\"state\": \"idle\"' >/dev/null"
E "'$B/jarvis-agents' run eod" > "$T/ag-run.txt" 2>&1; rc=$?
check "...Run now starts it in the background (the task runner) and returns at once" "[ $rc = 0 ] && grep -q 'Started' '$T/ag-run.txt' && waitfor 'ls \"$H\"/Work/briefs/*-eod.md'"
E "'$B/jarvis-agents' open eod" > "$T/ag-open.txt" 2>&1; rc=$?
check "...Open shows its last report in the reading page (the Windows path counts as inside its folder)" "[ $rc = 0 ] && grep -q 'Opened the last report' '$T/ag-open.txt'"
E "'$B/jarvis-agents' talk eod" > "$T/ag-talk.txt" 2>&1; rc=$?
check "...Talk opens the agent's Claude session in a terminal (jarvis-term), and Ask gets an answer (dates: no glibc %-d crash)" "[ $rc = 0 ] && grep -q 'End-of-day wrap agent' '$ST/windows/term.log' && E \"'$B/jarvis-agents' ask eod 'how did it go?'\" | grep -qx ok"
E "'$B/jarvis-agents' review" > "$T/ag-rev.txt" 2>&1; rc=$?
check "...Review starts in the background and finishes (Windows can't hand the lock over: the child waits for it)" "[ $rc = 0 ] && waitfor 'grep -q \"\\\"finished\\\"\" \"$H/.local/share/jarvis/agents-view/review.json\"' && grep -q '\"running\": false' '$H/.local/share/jarvis/agents-view/review.json'"
E "'$B/jarvis-agents' disable eod" > /dev/null 2>&1
check "...Switch Off" "E \"'$B/jarvis-agents' list --json --fresh\" > '$T/ag-l2.json' && grep -A4 '\"id\": \"eod\"' '$T/ag-l2.json' | grep -c '\"state\": \"off\"' >/dev/null"
cat > "$T/wpy.py" <<'PYEOF'
import datetime, os, subprocess, sys, time
assert time.strftime("%-d %b", time.localtime(0)) in ("1 Jan", "31 Dec")
assert datetime.date(2026, 12, 3).strftime("%-d.%-m 100%%") == "3.12 100%"
p = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(30)"])
os.killpg(p.pid, 9)
assert p.wait(10) is not None
PYEOF
check "the kit's Python on Windows: strftime's %-d (glibc's) works, os.killpg stops the process tree" "E \"'$WS/jrun-py' '$(cygpath -w "$T/wpy.py")'\""
# jarvis, the one command: Jarvis Chat when it's installed (a stand-in .exe here; JARVIS_WIN_NO_OPEN: nothing starts)
mkdir -p "$T/chat-app" && : > "$T/chat-app/jarvis-chat.exe"
E "JARVIS_CHAT_DEST='$T/chat-app' '$B/jarvis'; JARVIS_CHAT_DEST='$T/chat-app' '$B/jarvis' agents"
check "jarvis opens Jarvis Chat on Windows, and jarvis agents opens it on its Agents tab" "grep -q 'jarvis-chat \$' '$ST/windows/opened.log' && grep -q 'jarvis-chat --view agents' '$ST/windows/opened.log'"
E "JARVIS_CHAT_DEST='$T/none' '$B/jarvis' agents" > /dev/null 2>&1 < /dev/null
check "...without the app, jarvis agents shows their list in the reading page; jarvis help names the Windows guide" "grep -q 'End-of-day wrap' '$ST/agents-list.md' && E \"'$B/jarvis' help\" | grep -q 'jarvis windows'"
# The Today and Controls views' helpers, ported: jarvis-theme, jarvis-focus, jarvis-look; jarvis-return; jarvis-routine
E "'$B/jarvis-ctl' set theme on && '$B/jarvis-ctl' motion off"; rc=$?
check "Controls view: the theme and animation switches hold on Windows (jarvis-theme keeps them for the island to come)" "[ $rc = 0 ] && [ \"\$(cat '$H/.config/jarvis/hud-mode')\" = theme ] && [ \"\$(cat '$H/.config/jarvis/hud-motion')\" = off ] && E \"'$B/jarvis-ctl' status\" | grep -q '\"theme\": true'"
E "'$B/jarvis-ctl' set theme off" >/dev/null 2>&1
FW2=$T/focus-windows.tsv; printf '201\tDiscord\tgeneral - Discord\n202\tchrome\tPricing page - Docs\n203\tslack\tSlack | team\n' > "$FW2"
FE() { E "JARVIS_WIN_FAKE_WINDOWS='$(cygpath -w "$FW2")' $1"; }
FE "'$B/jarvis-focus' start 25 'the pricing page'" > "$T/focus.txt" 2>&1; rc=$?
check "Today view: Focus (jarvis-focus start) minimizes the distractions in its list (Discord, Slack), not your work" "[ $rc = 0 ] && grep -q '2 distractions minimized' '$T/focus.txt' && grep -q 'park	general - Discord' '$ST/windows/typed.log' && grep -q 'park	Slack | team' '$ST/windows/typed.log' && ! grep -q 'park	Pricing' '$ST/windows/typed.log'"
check "...Jarvis goes quiet, the nudges pause, the status shows it, and its end is set (the systemd-run stand-in)" "[ -e '$ST/focus' ] && [ -e '$H/.config/jarvis/nudge-paused' ] && E \"'$B/jarvis-ctl' status\" | grep -q 'Focusing on the pricing page' && waitfor \"E 'systemctl --user is-active --quiet jarvis-focus-end.service'\""
FE "'$B/jarvis-focus' stop" > "$T/focus2.txt" 2>&1
check "...Stop brings the two back, ends the timer and lifts the quiet" "grep -q 'everything.s back' '$T/focus2.txt' && grep -q 'unpark	201' '$ST/windows/typed.log' && grep -q 'unpark	203' '$ST/windows/typed.log' && [ ! -e '$ST/focus' ] && [ ! -e '$H/.config/jarvis/nudge-paused' ] && ! E 'systemctl --user is-active --quiet jarvis-focus-end.service'"
python -c "import sys,zlib,struct; c=lambda k,d: struct.pack('>I',len(d))+k+d+struct.pack('>I',zlib.crc32(k+d)); open(sys.argv[1],'wb').write(b'\x89PNG\r\n\x1a\n'+c(b'IHDR',struct.pack('>IIBBBBB',1,1,8,2,0,0,0))+c(b'IDAT',zlib.compress(b'\0\0\0\0'))+c(b'IEND',b''))" "$(cygpath -w "$T/shot.png")"
E "JARVIS_WIN_FAKE_SHOT='$(cygpath -w "$T/shot.png")' JARVIS_WIN_FAKE_WINDOWS='$(cygpath -w "$FW2")' '$B/jarvis-look' 'what is this?'" > "$T/look.txt" 2>&1; rc=$?
check "Today view: Look (jarvis-look) takes the window in front as a picture and asks Claude about it, read-only" "[ $rc = 0 ] && ls '$H'/.local/share/jarvis/look/*.png >/dev/null && ls '$H'/.local/share/jarvis/look/*.md >/dev/null && grep -q 'titled: general - Discord (Discord)' '$T/claude.log' && grep -q 'allowedTools Read WebSearch WebFetch' '$T/claude.log'"
printf 'import sys
sys.path.insert(0, sys.argv[1])
import winshot
assert callable(winshot.window) and callable(winshot.png)
' > "$T/shotimp.py"
check "...the picture is Windows' own screen copy, a PNG made with zlib (winshot.py; no real copy is taken in the tests)" "E \"'$WS/jrun-py' '$(cygpath -w "$T/shotimp.py")' '$(cygpath -w "$WS")'\""
check "jarvis-return (welcome back after 20 minutes locked) is installed, with jarvis-locked as on Omarchy" "[ -x '$B/jarvis-return' ] && [ -f '$H/.config/systemd/user/jarvis-return.service' ]"
E "'$B/jarvis-routine' add --name 'Inbox tidy' --calendar 'Mon..Fri 08:30' --task 'Draft replies to anything waiting on me'" > "$T/routine.txt" 2>&1; rc=$?
rid=$(E "'$B/jarvis-routine' list --json" | grep -o '"id": "inbox-tidy-[0-9a-f]*"' | cut -d'"' -f4)
check "jarvis-routine (from Jarvis for Mac): a routine said in one line becomes a scheduled job, a well-formed task" "[ $rc = 0 ] && [ -n '$rid' ] && WT xml jarvis-routine-$rid.timer | grep -q '<Monday /><Tuesday /><Wednesday /><Thursday /><Friday />' && E \"'$B/jarvis-routine' rm $rid\" >/dev/null && [ ! -e '$H/.config/systemd/user/jarvis-routine-$rid.timer' ]"

echo "== 6c. typing into a session's terminal (pretend windows: nothing is brought forward or typed)"
FW=$T/windows.tsv; TY=$ST/windows/typed.log
printf '101\tWindowsTerminal\tBilling fixes\n102\tWindowsTerminal\tJarvis\n103\tmintty\tJarvis\n104\tchrome\tBilling fixes - Docs\n' > "$FW"
WE() { E "JARVIS_WIN_FAKE_WINDOWS='$(cygpath -w "$FW")' $1"; }
WE "'$B/jarvis-term' send 'Billing fixes' 'run the {tests} +now'"; rc=$?
check "jarvis-term send: the one terminal window with that title gets the text (a browser tab of the same name doesn't count)" "[ $rc = 0 ] && grep -qP 'send\tBilling fixes\trun the \{tests\} \+now' '$TY'"
WE "'$B/jarvis-term' send Jarvis 'hello'"; rc=$?
check "...two terminal windows with that title: nothing is typed (exit 1)" "[ $rc = 1 ] && ! grep -q 'hello' '$TY'"
WE "'$B/jarvis-term' send Docs 'hello'"; rc=$?
check "...no terminal window with it: nothing is typed (exit 1)" "[ $rc = 1 ] && ! grep -q 'hello' '$TY'"
sleep 60 & spid=$!; swin=$(cat /proc/$spid/winpid)
hook "$swin" '{"session_id":"w-33333333","hook_event_name":"SessionStart","cwd":"'"$(cygpath -m "$T")"'","session_title":"Billing fixes"}'
hook "$swin" '{"session_id":"w-33333333","hook_event_name":"UserPromptSubmit","prompt":"fix the invoices"}'
WE "JARVIS_NATIVE_SESSIONS=off '$B/jarvis-sessions' send w-33333333 'and add a test'" > "$T/send2.txt" 2>&1; rc=$?
check "jarvis-sessions send: a live session gets the message in its own window" "[ $rc = 0 ] && grep -q 'Sent to Billing fixes' '$T/send2.txt' && grep -qP 'send\tBilling fixes\tand add a test' '$TY'"
kill "$spid" 2>/dev/null; wait "$spid" 2>/dev/null

echo "== 6d. the work and self modules"
check "work and self are installed; the Discord drivers and Hyprland's idle watcher aren't" "[ -x '$B/jarvis-meetings' ] && [ -x '$B/jarvis-night' ] && [ -x '$B/jarvis-self-report' ] && [ ! -e '$B/jarvis-discord' ] && [ ! -e '$B/jarvis-reply' ] && [ ! -d '$H/.config/jarvis/self-idle' ]"
check "the self timeline is the Windows one" "grep -q 'GetForegroundWindow' '$B/jarvis-self-timeline'"
check "the microphone check leaves Jarvis's own listeners out" "[ \"\$(E \"JARVIS_WIN_FAKE_MIC='Zoom,python,voice-command' python3 \\\"\\\$(cygpath -w '$WS/winmedia.py')\\\" mic\")\" = Zoom ]"
E "JARVIS_WIN_FAKE_MIC=Zoom JARVIS_WIN_NO_MEDIA=1 timeout 6 '$B/jarvis-meetings' watch" >/dev/null 2>&1
check "jarvis-meetings: an app on the microphone is a call: music paused, Jarvis quiet" "grep -q 'pause' '$ST/windows/media.log' && [ \"\$(cat '$ST/in-meeting')\" = call ]"
E "JARVIS_WIN_NO_MEDIA=1 omarchy-shell media playPause"
check "the media keys (omarchy-shell) go to Windows' media controls" "grep -q 'playpause' '$ST/windows/media.log'"
E "omarchy-launch-browser https://meet.example/abc; omarchy launch editor '$T/r.md'; omarchy system lock"
check "omarchy stand-ins: browser, reading a report, lock (written down, nothing opens or locks)" "grep -q 'meet.example/abc' '$ST/windows/opened.log' && grep -q 'view/r.html' '$ST/windows/opened.log' && grep -q 'lock' '$ST/windows/opened.log'"
check "omarchy-menu-input answers (the follow-up box after a meeting)" "[ \"\$(E \"JARVIS_WIN_INPUT='send the notes' omarchy-menu-input 'Follow-up'\")\" = 'send the notes' ]"
FG=$T/front.tsv; printf 'chrome\t(3) Inbox - Gmail\t0\n' > "$FG"
( E "JARVIS_WIN_FAKE_FG='$(cygpath -w "$FG")' JARVIS_SELF_POLL=0.3 '$B/jarvis-self-timeline' --seconds 4" ) & tl=$!
sleep 1.3; printf 'WindowsTerminal\tgit push --force origin main\t0\n' > "$FG"; sleep 1.3; printf 'WindowsTerminal\tgit push --force origin main\t400\n' > "$FG"; wait $tl
TLF=$H/.local/share/jarvis/self/timeline/$(date +%F).jsonl
check "the self timeline writes focus changes in Omarchy's format" "grep -q '\"ev\": \"daemon_start\"' '$TLF' && grep -q '\"ev\": \"focus\", \"cls\": \"chrome\", \"title\": \"Inbox - Gmail\"' '$TLF'"
check "...a terminal's command line is cut to the program (privacy)" "grep -q '\"cls\": \"WindowsTerminal\", \"title\": \"\\[cmd\\] git\"' '$TLF' && ! grep -q 'force' '$TLF'"
check "...and no input for a while is idle" "grep -q '\"ev\": \"idle_start\"' '$TLF'"
check "the timeline runs as a task at logon (from its .service)" "WT xml jarvis-self-timeline.service | grep -q '<LogonTrigger>'"

echo "== 6e. the voice (pretend key, microphone and whisper: nothing is recorded, heard or downloaded)"
rm -f "$ST/in-meeting"   # 6d's pretend call is over (Jarvis keeps quiet during one)
check "the voice path is installed: voice-command, the keys, jarvis-win, the Windows dismiss and privacy, Kokoro's speak.py" "[ -x '$B/voice-command' ] && [ -x '$B/jarvis-talkkey' ] && [ -x '$B/jarvis-win' ] && grep -q 'thrown away' '$B/jarvis-dismiss' && grep -q 'talk key' '$B/jarvis-privacy' && [ -f '$H/.local/share/kokoro/speak.py' ] && [ -f '$WS/voice.sh' ]"
check "the keys run as a task at logon (from jarvis-talkkey.service)" "WT xml jarvis-talkkey.service | grep -q '<LogonTrigger>'"
W "$H/.local/share/jarvis-kit/kit/bin/jarvis-kit" setup-stt --dry-run > "$T/stt-dry.log" 2>&1
check "jarvis-kit setup-stt --dry-run: whisper.cpp's Windows build and the base model, each with its checksum; nothing downloaded" "grep -q 'whisper.cpp/releases/download/b5907/whisper-bin-x64.zip' '$T/stt-dry.log' && grep -q 'ggml-base.bin' '$T/stt-dry.log' && [ ! -e '$H/.local/share/jarvis/whisper/ggml-base.bin' ] && [ ! -e '$H/.local/share/jarvis/whisper/whisper-bin-x64.zip' ] && grep -q ecca07b277d943e9 '$H/.local/share/jarvis-kit/kit/bin/jarvis-kit'"
W "$H/.local/share/jarvis-kit/kit/bin/jarvis-kit" setup-voice --dry-run > "$T/voice-dry.log" 2>&1
check "jarvis-kit setup-voice --dry-run: Kokoro in a Windows venv (Scripts), nothing downloaded" "grep -q 'venv/Scripts/python.exe' '$T/voice-dry.log' && grep -q 'kokoro-v1.0.onnx' '$T/voice-dry.log' && [ ! -e '$H/.local/share/kokoro/venv' ] && [ ! -e '$H/.local/share/kokoro/kokoro-v1.0.onnx' ]"
check "the keys: Win+Alt+V to talk, Win+Alt+. to stop, by default" "E \"'$B/jarvis-talkkey' keys\" | grep -qP '^talk\twin\+alt\+v\$' && E \"'$B/jarvis-talkkey' keys\" | grep -qP '^stop\twin\+alt\+period\$'"
cp "$H/.config/jarvis/kit.env" "$T/kit.env.bak"; printf 'JARVIS_WIN_KEY_TALK="ctrl+alt+space"\nJARVIS_WIN_KEY_MUTE="hyper+q"\n' >> "$H/.config/jarvis/kit.env"
check "...another talk key from kit.env; one it doesn't know is flagged" "E \"'$B/jarvis-talkkey' keys\" | grep -qP '^talk\tctrl\+alt\+space\$' && E \"'$B/jarvis-talkkey' keys\" | grep -q 'hyper+q.*not a key'"
cp "$T/kit.env.bak" "$H/.config/jarvis/kit.env"
# a pretend recording, a pretend whisper.cpp (says what heard.txt says) and its model
PYW=$(E 'echo "$JARVIS_PYTHON"')   # the real Python (a bare python3 here may be Windows' Store placeholder)
"$PYW" -c "import wave,sys; w=wave.open(sys.argv[1],'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(16000); w.writeframes(b'\x01\x00'*8000); w.close()" "$(cygpath -w "$T/hello.wav")"
printf '%s\n' '#!/bin/bash' 'echo "ARGS $*" >> "${FAKE_STATE:?}/whisper.log"; cat "$FAKE_STATE/heard.txt"' > "$FAKE/whisper-cli"
chmod +x "$FAKE/whisper-cli"; mkdir -p "$H/.local/share/jarvis/whisper"; echo model > "$H/.local/share/jarvis/whisper/ggml-base.bin"
REC="JARVIS_WIN_FAKE_REC='$(cygpath -w "$T/hello.wav")'"
E "$REC pw-record --rate 16000 --channels 1 '$T/rec.wav' & p=\$!; sleep 1.5; : > '$T/rec.wav.stop'; wait \$p"
check "pw-record (winrec.py): records until FILE.stop, then tidies the stop file" "cmp -s '$T/hello.wav' '$T/rec.wav' && [ ! -e '$T/rec.wav.stop' ]"
KEYS() { printf '%s\n' "$@" > "$T/keys.txt"; E "$REC JARVIS_WIN_FAKE_KEYS='$(cygpath -w "$T/keys.txt")' timeout 60 '$B/jarvis-talkkey'"; }
echo "be quiet" > "$T/heard.txt"
KEYS "talk 1.2"
check "hold the talk key, let go: recorded, whisper.cpp hears it, Jarvis acts (\"be quiet\" = muted)" "[ -e '$H/.config/say/muted' ] && grep -q 'ggml-base.bin' '$T/whisper.log' && grep -q 'command.wav' '$T/whisper.log'"
check "...the steps show as notifications (Listening…) and the recording is put away" "grep -q 'Listening' '$ST/windows/notified.log' && [ ! -e '$H/.local/state/voice-command/rec.pid' ]"
echo "talk to me" > "$T/heard.txt"
KEYS "talk 0.1" "wait 1" "talk 0.1"
check "a quick tap keeps listening until the next tap (\"talk to me\" = unmuted, and it says so)" "[ ! -e '$H/.config/say/muted' ] && grep -q \"I'm back.\" '$ST/windows/said.log'"
E "'$B/jarvis-privacy'" >/dev/null 2>&1; n=$(wc -l < "$T/whisper.log")
KEYS "talk 0.8"
check "privacy key: microphone off, the talk key records nothing and says why" "[ \"\$(E \"'$B/jarvis-privacy' status\")\" = off ] && [ \$(wc -l < '$T/whisper.log') = $n ] && grep -q 'The microphone is off' '$ST/windows/notified.log'"
E "'$B/jarvis-privacy'" >/dev/null 2>&1
check "...and back on" "[ \"\$(E \"'$B/jarvis-privacy' status\")\" = on ]"
E "$REC '$B/voice-command' start" >/dev/null 2>&1; rp=$(cat "$H/.local/state/voice-command/rec.pid" 2>/dev/null)
check "voice-command start: listening" "[ -n '$rp' ] && kill -0 '$rp'"
E "'$B/jarvis-dismiss'" >/dev/null 2>&1; sleep 0.5
check "the stop key (jarvis-dismiss) throws a recording away" "! kill -0 '$rp' 2>/dev/null && [ ! -e '$H/.local/state/voice-command/rec.pid' ] && [ ! -e '$H/.local/state/voice-command/command.wav' ]"
mv "$H/.local/share/jarvis/whisper/ggml-base.bin" "$T/model.bak"
echo "be quiet" > "$T/heard.txt"
E "JARVIS_STT=whisper $REC '$B/voice-command' start; sleep 1; JARVIS_STT=whisper '$B/voice-command' stop" >/dev/null 2>&1
check "no speech-to-text set up: Jarvis says how to get it (and does nothing)" "grep -q \"can't turn speech into text yet: run jarvis-kit setup-stt\" '$ST/windows/notified.log' && [ ! -e '$H/.config/say/muted' ]"
E "JARVIS_WIN_FAKE_STT='be quiet' $REC '$B/voice-command' start; sleep 1; JARVIS_WIN_FAKE_STT='be quiet' '$B/voice-command' stop" >/dev/null 2>&1
check "...without whisper.cpp, Windows' own speech recognition is asked (winstt.py)" "[ -e '$H/.config/say/muted' ]"
rm -f "$H/.config/say/muted"; mv "$T/model.bak" "$H/.local/share/jarvis/whisper/ggml-base.bin"
WE "'$B/jarvis-win' windows" > "$T/win.txt"
check "jarvis-win windows lists them; focus brings one forward by title words" "grep -qP '^chrome\tBilling fixes - Docs\$' '$T/win.txt' && WE \"'$B/jarvis-win' focus 'fixes docs'\" && grep -qP 'focus\tBilling fixes - Docs' '$TY'"
mkdir -p "$T/startmenu/Office"; : > "$T/startmenu/Spotify.lnk"; : > "$T/startmenu/Office/Microsoft Word.lnk"; : > "$T/startmenu/Uninstall Spotify.lnk"
SM="JARVIS_WIN_START_MENU='$(cygpath -w "$T/startmenu")'"
E "$SM '$B/jarvis-win' open spotify; $SM '$B/jarvis-win' open word; '$B/jarvis-win' open https://example.com/x" >/dev/null
check "jarvis-win open: an app by its Start menu name (not its uninstaller), a website" "grep -qP '\tC:.*startmenu.Spotify.lnk\$' '$ST/windows/opened.log' && grep -q 'Microsoft Word.lnk' '$ST/windows/opened.log' && grep -q 'example.com/x' '$ST/windows/opened.log' && ! grep -q 'Uninstall' '$ST/windows/opened.log'"
check "...an app it can't find: exit 1, nothing opened" "! E \"$SM '$B/jarvis-win' open 'no such app'\""
E "JARVIS_WIN_NO_MEDIA=1 '$B/jarvis-win' volume 40; JARVIS_WIN_NO_MEDIA=1 '$B/jarvis-win' media next; '$B/jarvis-win' lock" >/dev/null
check "jarvis-win volume, media keys, lock (written down, nothing changes)" "grep -q 'volume 40' '$ST/windows/media.log' && grep -qP '\tnext\$' '$ST/windows/media.log' && grep -qP '\tlock\$' '$ST/windows/opened.log'"
printf '%s\n' '#!/bin/bash' 'echo "ARGS $*" >> "${FAKE_STATE:?}/kokoro.log"' "python3 -c \"import sys,array; sys.stdout.buffer.write(array.array('f',[0.25]*2400).tobytes())\"" > "$FAKE/kokoro-py"
chmod +x "$FAKE/kokoro-py"; echo onnx > "$H/.local/share/kokoro/kokoro-v1.0.onnx"
E "JARVIS_KOKORO_PY='$FAKE/kokoro-py' '$B/say' 'Hello from Kokoro'"
check "say: with Kokoro downloaded it speaks with Kokoro (af_heart), played as 24 kHz sound (to a file in the tests)" "grep -q 'speak.py af_heart Hello from Kokoro' '$T/kokoro.log' && '$PYW' -c \"import wave,sys; w=wave.open(sys.argv[1]); sys.exit(not (w.getframerate()==24000 and w.getnframes()==2400))\" \"\$(cygpath -w '$ST/windows/last-said.wav')\""
rm -f "$H/.local/share/kokoro/kokoro-v1.0.onnx"
if [ "$HAVE_JQ" = 0 ]; then
  skipped "a spoken command through the quick brain (stand-in Claude): needs jq"
else
  echo "open spotify" > "$T/heard.txt"; KEYS "talk 1.2"
  check "a spoken command goes to the quick brain with the Windows prompt and jarvis-win allowed; the answer is spoken" "grep -q 'voice-command assistant on a Windows PC' '$T/claude.log' && grep -q 'Bash(jarvis-win:\*)' '$T/claude.log' && tail -1 '$ST/windows/said.log' | grep -q ok"
fi

echo "== 7. jobs, the morning brief and the pause switch (stand-in Claude)"
if [ "$HAVE_JQ" = 0 ]; then
  skipped "no jq on this PC (install-windows.ps1 installs it; or JQ_DIR=<folder with jq.exe>)"
else
  check "the stand-in Claude is the one found (never the real one)" "[ \"\$(E 'command -v claude')\" = '$FAKE/claude' ]"
  id=$(E "'$B/jarvis-do' --quiet --wait 'research the cheapest 1TB NVMe'" | head -1)
  check "jarvis-do: a job runs in the background and finishes" "[ -n '$id' ] && grep -q '\"status\": *\"done\"' '$H/.local/share/jarvis/jobs/$id/job.json'"
  check "...its report and spoken line are kept" "grep -q 'All good.' '$H/.local/share/jarvis/jobs/$id/result.md' && grep -q 'The job is done, sir.' '$H/.local/share/jarvis/jobs/$id/job.json'"
  check "...Claude was asked as a delegated job, with the Windows rule" "grep -q 'This is Windows, in Git Bash' '$H/.local/share/jarvis/jobs/$id/prompt.txt'"
  E "'$B/jarvis-jobs' list" > "$T/jobs-list.txt" 2>&1   # to a file: grep -q quitting early would be a SIGPIPE under pipefail
  check "jarvis-jobs lists it" "grep -q 'research the cheapest' '$T/jobs-list.txt'"
  id2=$(E "'$B/jarvis-do' --wait 'tell me when done'" | head -1)
  # jarvis-notify writes its notification from a background subshell: give it a moment after the job ends
  for _ in $(seq 40); do grep -q 'tell me when done' "$ST/windows/notified.log" 2>/dev/null && break; sleep 0.25; done
  check "a job that isn't quiet notifies and speaks its line" "grep -q 'The job is done, sir.' '$ST/windows/said.log' && grep -q 'tell me when done' '$ST/windows/notified.log'"
  E "JARVIS_WIN_LOCKED=0 '$B/morning-brief'" > "$T/brief.log" 2>&1
  check "morning-brief writes today's brief and speaks it" "ls '$H/Work/briefs/'\$(date +%F).md && grep -q 'Good morning. Two things today.' '$ST/windows/said.log'"
  E "'$B/jarvis-ctl' pause" >/dev/null 2>&1
  id3=$(E "'$B/jarvis-do' --quiet --wait 'should not run'" | head -1)
  check "paused (jarvis-ctl pause): a job is skipped, Claude isn't called" "grep -q '\"status\": *\"skipped\"' '$H/.local/share/jarvis/jobs/$id3/job.json' && ! grep -q 'should not run' '$T/claude.log'"
  E "'$B/jarvis-ctl' resume" >/dev/null 2>&1
fi

echo "== 7b. jarvis-kit doctor and the Windows Sandbox kit"
E "jarvis-kit doctor" > "$T/doctor.log" 2>&1
check "jarvis-kit, the command on PATH, runs: a launcher into the kit's copy (Git Bash can't link it)" "grep -q 'exec bash .*jarvis-kit/kit/bin/jarvis-kit' '$B/jarvis-kit' && grep -q '==> Settings' '$T/doctor.log'"
check "jarvis-kit doctor: the Windows checks (Python, line endings, Git Bash launchers, hooks, Task Scheduler, keys, voice)" "grep -q '==> Windows' '$T/doctor.log' && grep -q 'the real Python is remembered' '$T/doctor.log' && grep -q 'Linux line endings' '$T/doctor.log' && grep -q \"Jarvis's hooks are in\" '$T/doctor.log' && grep -q '==> Task Scheduler' '$T/doctor.log' && grep -q '==> Voice' '$T/doctor.log'"
check "...no Omarchy, Hyprland or pacman advice on Windows" "! grep -qiE 'omarchy|hyprland|pacman|SUPER\\+' '$T/doctor.log'"
check "...it ends with what to fix, numbered, or says all is well" "grep -qE 'thing\\(s\\) to fix|All good|all good' '$T/doctor.log'"
check "...the talk key's task is checked on its own (every install switches it on)" "grep -q 'the talk key has its task' '$T/doctor.log'"
cat > "$T/oem.py" <<'PYEOF'
import sys
sys.path.insert(0, sys.argv[1])
import wintasks
print(sys.flags.utf8_mode, wintasks.console_text(bytes([0x6e, 0xc6, 0x6f])))
PYEOF
check "a console tool's own code page (850: the ã of não is byte C6) is read as such, even in Python's UTF-8 mode" "[ \"\$(E \"python3 '\$(cygpath -w '$T/oem.py')' '\$(cygpath -w '$WS')'\")\" = '1 não' ]"
E "systemctl --user disable jarvis-talkkey.service" >/dev/null 2>&1
E "jarvis-kit doctor" > "$T/doctor-tk.log" 2>&1
printf 'unit jarvis-talkkey.service\n' >> "$H/.local/share/jarvis-kit/manifest"
E "jarvis-kit doctor" > "$T/doctor-tk-off.log" 2>&1
sed -i '/^unit jarvis-talkkey.service$/d' "$H/.local/share/jarvis-kit/manifest"
E "systemctl --user enable jarvis-talkkey.service" >/dev/null 2>&1
check "...a talk key without its task is something to fix, with the command that makes it" "grep -q 'systemctl --user enable --now jarvis-talkkey.service' '$T/doctor-tk.log' && grep -qE 'thing\\(s\\) to fix' '$T/doctor-tk.log' && E 'systemctl --user is-enabled --quiet jarvis-talkkey.service'"
check "...one the install had switched on and the person switched off is a note, with the command that puts it back" "grep -q 'the talk key is switched off' '$T/doctor-tk-off.log' && grep -q 'systemctl --user enable --now jarvis-talkkey.service' '$T/doctor-tk-off.log' && ! grep -q 'the talk key has its task' '$T/doctor-tk-off.log'"
bash "$KIT/tests/windows-sandbox.sh" "$T/sbx" > "$T/sbx.log" 2>&1
check "tests/windows-sandbox.sh: a Sandbox config with the kit, Git and Python mapped read-only, and a start script" "'$PYW' -c 'import sys,xml.etree.ElementTree as E; E.parse(sys.argv[1])' \"\$(cygpath -w '$T/sbx/jarvis-sandbox.wsb')\" && [ \$(grep -c '<ReadOnly>true</ReadOnly>' '$T/sbx/jarvis-sandbox.wsb') = 4 ] && grep -qF '<Command>C:\jarvis-sandbox\start.cmd</Command>' '$T/sbx/jarvis-sandbox.wsb' && grep -q 'install-windows.ps1' '$T/sbx/start.cmd' && [ \$(tr -cd '\r' < '$T/sbx/start.cmd' | wc -c) -gt 0 ]"   # CRLF for cmd.exe (Git Bash's grep hides \r, so count them)

echo "== 7c. the agent loop: start, status file, stop (a pretend Hub and stand-in Claude: no real card, no network)"
LJ=$H/.config/jarvis; LS=$ST/loop; LSTAT=$ST/loop-status.json; HUBF=$T/loop-hub.json
git init -q --bare -b dev "$T/shop.git" && git clone -q "$T/shop.git" "$T/shop-yours" 2>/dev/null &&
  git -C "$T/shop-yours" -c user.name=t -c user.email=t@t commit -q --allow-empty -m one && git -C "$T/shop-yours" push -q origin HEAD:dev 2>/dev/null
cp -r "$T/shop-yours" "$T/other-yours"
cat > "$LJ/loop.json" <<'JEOF'
{"enabled": false, "lane": "test", "me": "Kim", "hours": [0, 24], "weekends": true, "every_min": 0.05,
 "hub_lanes": true, "hub_lane": "alex", "claude_config_dir": "~/.local/share/jarvis/loop/claude",
 "agents_file": "~/.config/jarvis/loop-agents.json",
 "products": {"shop": {"repo": "org/shop", "base": "dev"}, "other": {"repo": "org/other", "base": "dev"}}}
JEOF
cat > "$HUBF" <<'JEOF'
{"tasks": [{"id": "t26-1", "code": "T26-1", "title": "Fix the cart", "product": "shop", "stage": "Approved", "status": "sprint", "size": "S", "loop_attempts": 0},
           {"id": "t26-2", "code": "T26-2", "title": "Not this lane's", "product": "other", "stage": "Approved", "status": "sprint", "size": "S", "loop_attempts": 0}],
 "comments": [], "products": [{"key": "shop", "lane": "alex", "active": true}, {"key": "other", "lane": "sam", "active": true}]}
JEOF
PYL=$(E 'echo "$JARVIS_PYTHON"')   # the real Python
LE() { E "JARVIS_LOOP_HUB_FAKE='$(cygpath -w "$HUBF")' JARVIS_WEEKEND=1 $1"; }
st() { "$PYL" -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2], {}, {"d": d}))' "$(cygpath -w "$LSTAT")" "$1" 2>/dev/null; }
hub() { "$PYL" -c 'import json,sys; d=json.load(open(sys.argv[1])); t={x["code"]: x for x in d["tasks"]}; print(eval(sys.argv[2], {}, {"t": t, "d": d}))' "$(cygpath -w "$HUBF")" "$1" 2>/dev/null; }
check "jarvis-loop and its Stop hook are installed, through jrun-py" "head -1 '$B/jarvis-loop' | grep -qx '#!/bin/bash $WS/jrun-py' && [ -x '$B/jarvis-loop-check' ] && [ -x '$B/jarvis-human' ]"
check "...no timer for it on Windows (nothing starts it by itself)" "grep -q 'jarvis-eod\\.timer' '$H/.local/share/jarvis-kit/manifest' && ! grep -q 'jarvis-loop\\.\\(timer\\|service\\)' '$H/.local/share/jarvis-kit/manifest' && ! grep 'enable --now' '$T/install.log' | grep -q jarvis-loop"
LE "'$B/jarvis-loop' start --dry" > "$T/loop-start0.log" 2>&1; rc=$?
check "start refuses without the loop's own Claude home, agents and checkouts" "[ $rc != 0 ] && grep -q 'not started' '$T/loop-start0.log' && grep -q \"wasn't made by the loop\" '$T/loop-start0.log' && grep -q 'shop: no agent' '$T/loop-start0.log' && [ ! -e '$LSTAT' ]"
LE "'$B/jarvis-loop' claude --version" < /dev/null > "$T/loop-claude.log" 2>&1
check "jarvis-loop claude makes the loop's own Claude home and runs Claude there" "[ -f '$H/.local/share/jarvis/loop/claude/.jarvis-loop-home' ] && grep -q 'ARGS --version' '$T/claude.log'"
sed 's#~/.local/share/jarvis/loop/claude#~/.claude#' "$LJ/loop.json" > "$T/loop-own.json"
E "JARVIS_LOOP_CONFIG='$(cygpath -w "$T/loop-own.json")' '$B/jarvis-loop' claude --print-me" < /dev/null > "$T/loop-own.log" 2>&1
check "...never your own ~/.claude" "grep -q 'your own Claude home' '$T/loop-own.log' && ! grep -q 'print-me' '$T/claude.log'"
LE "'$B/jarvis-loop' checkout shop --from '$T/shop-yours'" > "$T/loop-co.log" 2>&1
LE "'$B/jarvis-loop' checkout other --from '$T/other-yours'" >> "$T/loop-co.log" 2>&1
check "jarvis-loop checkout: a git worktree of its own, written to its own agents file" "[ -d '$H/.local/share/jarvis/loop/worktrees/shop/.git' ] || [ -f '$H/.local/share/jarvis/loop/worktrees/shop/.git' ] && grep -q 'worktrees/shop' '$LJ/loop-agents.json' && git -C '$T/shop-yours' worktree list | grep -q 'worktrees/shop'"
HSUM=$(sha256sum < "$HUBF")
LE "'$B/jarvis-loop' start --dry" > "$T/loop-start1.log" 2>&1
check "start --dry: the runner runs, and says where its status file is" "grep -q 'started (dry' '$T/loop-start1.log' && grep -q 'loop-status.json' '$T/loop-start1.log'"
check "...the status file: running, its pid, lane, dry, when it started" "[ \"\$(st 'd[\"running\"] and d[\"lane\"] == \"loop:test\" and d[\"dry\"] and bool(d[\"pid\"]) and bool(d[\"started_at\"])')\" = True ]"
waitfor "[ \"\$(st 'd[\"last_result\"]')\" = 'pass ok' ]"
check "...a pass ran: it would claim the lane's card, and not the other lane's product" "grep -q 'claim_task.*T26-1' '$LS/runner.log' && grep -q \"other: not in the Hub's lane\" '$LS/runner.log' && ! grep -q 'T26-2' '$LS/runner.log'"
check "...and wrote nothing to the Hub (dry)" "[ \"\$(sha256sum < '$HUBF')\" = '$HSUM' ]"
LE "'$B/jarvis-loop' start --dry" > "$T/loop-start2.log" 2>&1
check "a second start is refused while it runs" "grep -q 'already running' '$T/loop-start2.log'"
RPID=$(st 'd["pid"]')
LE "'$B/jarvis-loop' stop" > "$T/loop-stop1.log" 2>&1
check "jarvis-loop stop: the runner is gone, the status file says so" "grep -q '^stopped' '$T/loop-stop1.log' && [ \"\$(st 'd[\"running\"]')\" = False ] && st 'd[\"last_result\"]' | grep -q stopped && ! tasklist.exe //FI 'PID eq $RPID' //NH | grep -q '$RPID'"
n1=$(grep -c -- '--- pass' "$LS/runner.log"); sleep 5
check "...and it stays stopped (no pass after it)" "[ \"\$(grep -c -- '--- pass' '$LS/runner.log')\" = '$n1' ] && [ \"\$(st 'd[\"running\"]')\" = False ] && [ -f '$LS/runner.stop' ]"
"$PYL" - "$(cygpath -w "$LJ/loop.json")" <<'PYEOF'
import json, sys; p = sys.argv[1]; d = json.load(open(p)); d["account"] = "someone@example.com"; json.dump(d, open(p, "w"))
PYEOF
LE "'$B/jarvis-loop' start" > "$T/loop-start3.log" 2>&1
check "a real start checks the account the loop's Claude home is logged in as (the setting)" "grep -q 'but account is someone@' '$T/loop-start3.log' && [ \"\$(st 'd[\"running\"]')\" = False ]"
if [ "$HAVE_JQ" = 1 ]; then
  "$PYL" - "$(cygpath -w "$LJ/loop.json")" "$(cygpath -w "$LJ/loop-agents.json")" <<'PYEOF'
import json, sys
d = json.load(open(sys.argv[1])); d.pop("account"); json.dump(d, open(sys.argv[1], "w"))
a = json.load(open(sys.argv[2])); [v.update(session="00000000-0000-0000-0000-000000000001") for v in a.values()]; json.dump(a, open(sys.argv[2], "w"))
PYEOF
  YOURS_HEAD=$(git -C "$T/shop-yours" rev-parse --abbrev-ref HEAD)
  LE "'$B/jarvis-loop' start" > "$T/loop-start4.log" 2>&1
  waitfor "[ \"\$(st 'd[\"card\"]')\" = T26-1 ]" || waitfor "[ \"\$(st 'd[\"card\"]')\" = T26-1 ]"
  check "a real start (stand-in Claude): the lane is on, the card is claimed and its build runs, the status file names it" "grep -q '\"enabled\": true' '$LJ/loop.json' && [ \"\$(hub 't[\"T26-1\"][\"stage\"], t[\"T26-1\"][\"claimed_by\"]')\" = \"('Building', 'loop:test')\" ] && [ \"\$(st 'd[\"card\"]')\" = T26-1 ]"
  waitfor "grep -q 'Hub card T26-1' '$T/claude.log'"
  check "...the build runs Claude in the loop's own home, in the loop's own checkout (yours untouched)" "grep -q 'CCD .*jarvis.loop.claude' '$T/claude.log' && grep -q 'CWD .*worktrees/shop' '$T/claude.log' && [ \"\$(git -C '$T/shop-yours' rev-parse --abbrev-ref HEAD)\" = '$YOURS_HEAD' ]"
  check "...the other lane's card is never touched" "[ \"\$(hub 't[\"T26-2\"].get(\"claimed_by\")')\" = None ]"
  BPID=$(st 'd["builds"][0]["pid"]')
  LE "'$B/jarvis-loop' stop" > "$T/loop-stop2.log" 2>&1
  sleep 1
  check "...everything the build started is gone too (Git Bash's own children included)" "! for p in /proc/[0-9]*; do tr '\\0' ' ' < \$p/cmdline 2>/dev/null; echo; done | grep -q '^sleep 600'"
  check "stop: the build is stopped and its card goes back to Approved (not an attempt)" "grep -q 'builds stopped: T26-1' '$T/loop-stop2.log' && [ \"\$(hub 't[\"T26-1\"][\"stage\"], t[\"T26-1\"].get(\"loop_attempts\") or 0')\" = \"('Approved', 0)\" ] && ! tasklist.exe //FI 'PID eq $BPID' //NH | grep -q '$BPID'"
  check "...the lane is off, the status file says stopped, with the stopped build" "grep -q '\"enabled\": false' '$LJ/loop.json' && [ \"\$(st 'd[\"running\"], d[\"stopped_builds\"]')\" = \"(False, ['T26-1'])\" ]"
  sleep 4
  check "...and nothing starts again by itself" "[ \"\$(st 'd[\"running\"]')\" = False ] && [ \"\$(hub 't[\"T26-1\"][\"stage\"]')\" = Approved ]"
else
  skipped "the loop's real start and stop with a build (needs jq for jarvis-agent)"
fi
E "'$B/jarvis-loop' simulate" > "$T/loop-sim.log" 2>&1
check "jarvis-loop simulate: the whole loop on a fake world ends where it should on Windows" "grep -q 'every scenario ended where it should' '$T/loop-sim.log'"
cat > "$T/human.py" <<'PYEOF'
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("jarvis_human", sys.argv[1])
spec = importlib.util.spec_from_loader("jarvis_human", loader); mod = importlib.util.module_from_spec(spec); loader.exec_module(mod)
steps = mod.steps_in("SPOKEN: done\n---\n## Decisions (for Kim)\n- Which price? I'd pick 9 EUR.\n", "Kim")
sys.exit(0 if steps and "Which price" in steps[0][1] else 1)
PYEOF
check "jarvis-human's parser (how the loop reads an agent's questions) runs on Windows" "E \"python3 '\$(cygpath -w '$T/human.py')' '\$(cygpath -w '$B/jarvis-human')'\""

echo "== 8. uninstall"
E "systemctl --user enable jarvis-eod.timer" >/dev/null 2>&1   # a job switched on after the install: uninstall must find it too
check "(a job switched on after the install is recorded as a task)" "[ -f '$ST/windows/tasks/jarvis-eod.xml' ]"
E "jarvis-kit uninstall --yes" > "$T/uninstall.log" 2>&1
check "jarvis-kit uninstall (the command on PATH) takes the kit's files out, the jarvis-kit command too" "[ ! -e '$B/jarvis-do' ] && [ ! -e '$WS/wintasks.py' ] && [ ! -e '$B/jarvis-kit' ] && [ ! -e '$H/.local/share/jarvis-kit/kit' ]"
check "...deletes every task Jarvis registered, by its own records (here: only written down)" "grep -q 'schtasks /Delete /F /TN .Jarvis.jarvis-eod' '$ST/windows/tasks/schtasks.log' && ! ls '$ST/windows/tasks/'*.xml"
check "...and Jarvis's hooks and rules line out of this HOME's Claude settings" "! grep -q jarvis-session-hook '$H/.claude/settings.json' 2>/dev/null && ! grep -q 'kit-rules.md' '$H/.claude/CLAUDE.md' 2>/dev/null"
left=$(cd "$H" && while IFS= read -r f; do [ -e "$f" ] && echo "$f"; done < <(grep -h '^file ' "$H"/.local/share/jarvis-kit/manifest.uninstalled-* | cut -d' ' -f2-))
check "...not one installed file is left" "[ -z '$left' ]"
check "...what Jarvis wrote for you is kept (without --purge)" "[ -s '$ST/windows/said.log' ]"
H2=$T/home2; mkdir -p "$H2"
env HOME="$H2" bash "$KIT/install.sh" --yes --no-setup-voice --name Sam --modules core > "$T/install2.log" 2>&1
env HOME="$H2" bash -c ". '$H2/.local/share/jarvis/windows/env.sh'; jarvis-kit uninstall --yes --purge" > "$T/purge.log" 2>&1
check "uninstall --purge on a fresh install: nothing of Jarvis is left (only the empty ~/.claude Claude Code uses)" "[ \"\$(cd '$H2' && find . -mindepth 1 | sort | tr '\\n' ' ')\" = './.claude ' ]"

echo "== 9. next to another Claude Code setup (other tools' hooks, a CLAUDE.md of your own)"
# a PC that already has a working setup: settings.json with other tools' hooks (CRLF, an accent, an env block) and a
# CLAUDE.md of its own (CRLF). Jarvis must leave both exactly as they are, unless told otherwise.
H3=$T/home3; mkdir -p "$H3/.claude"
printf '{\r\n  "env": {\r\n    "SOME_TOOL": "1"\r\n  },\r\n  "hooks": {\r\n    "SessionStart": [\r\n      {\r\n        "hooks": [\r\n          {\r\n            "type": "command",\r\n            "command": "python -I other-tool/boot.py caf\xc3\xa9"\r\n          }\r\n        ]\r\n      }\r\n    ],\r\n    "Stop": [\r\n      {\r\n        "hooks": [\r\n          {\r\n            "type": "command",\r\n            "command": "other-tool-gate"\r\n          }\r\n        ]\r\n      }\r\n    ]\r\n  }\r\n}\r\n' > "$H3/.claude/settings.json"
printf '# My rules\r\n\r\n- keep it short\r\n' > "$H3/.claude/CLAUDE.md"
sums3() { (cd "$H3/.claude" && sha256sum settings.json CLAUDE.md); }
SUMS3=$(sums3)
I3() { env HOME="$H3" bash "$KIT/install.sh" --yes --no-setup-voice --name Sam --modules core,work "$@"; }
U3() { env HOME="$H3" bash -c ". '$H3/.local/share/jarvis/windows/env.sh'; jarvis-kit uninstall --yes"; }
newer3() { find "$H3" -newer "$T/mark3"; }
touch "$T/mark3"; sleep 1
I3 --dry-run > "$T/dry3.log" 2>&1
check "--dry-run next to it: nothing written in the home, both files as they were" '[ -z "$(newer3)" ] && [ "$(sums3)" = "$SUMS3" ]'
check "...and it says so: both files left alone, Jarvis's runs without their hooks, only the talk key" "grep -q 'has 2 hook(s) of other tools: left exactly as it is' '$T/dry3.log' && grep -q 'CLAUDE.md is yours: left exactly as it is' '$T/dry3.log' && grep -q 'JARVIS_CLAUDE_ISOLATE=1' '$T/dry3.log' && grep -q 'held back.*jarvis-eod.timer.*jarvis-night.timer' '$T/dry3.log'"
I3 --dry-run --allow-claude-hooks --allow-claude-md > "$T/dry3b.log" 2>&1
check "--dry-run --allow-claude-hooks --allow-claude-md: the exact change to both files, as a diff, and still nothing written" "grep -q '^      +.*jarvis-session-hook' '$T/dry3b.log' && grep -q '^      +@~/.config/jarvis/kit-rules.md' '$T/dry3b.log' && grep -q '^      @@ ' '$T/dry3b.log' && [ -z \"\$(newer3)\" ]"
I3 > "$T/inst3.log" 2>&1
check "install next to it: settings.json and CLAUDE.md byte for byte as they were, nothing else in ~/.claude" '[ "$(sums3)" = "$SUMS3" ] && [ "$(ls -A "$H3/.claude" | tr "\n" " ")" = "CLAUDE.md settings.json " ]'
check "...Jarvis's own Claude runs are set to skip their hooks (kit.env JARVIS_CLAUDE_ISOLATE=1)" "grep -qE '^JARVIS_CLAUDE_ISOLATE=\"?1\"?\$' '$H3/.config/jarvis/kit.env'"
check "...the script that adds Jarvis's hooks isn't installed (no use there); the summary says the timed jobs are off" "[ ! -e '$H3/.local/share/jarvis/mac/claude-hooks.py' ] && grep -q 'The timed jobs (morning brief.*are off: ./install.sh --allow-background-jobs' '$T/inst3.log'"
check "...the summary says the company is a placeholder (JARVIS_COMPANY, then jarvis-kit render)" "grep -q 'Your company is \"your company\" for now (a placeholder): set JARVIS_COMPANY' '$T/inst3.log'"
check "...the agents' browser is this PC's Chrome or Edge, as C:/... (not /usr/bin/chromium)" "(. '$H3/.config/jarvis/kit.env'; [[ \$JARVIS_CHROMIUM =~ ^[A-Za-z]:/.*/(chrome|msedge)\.exe\$ ]] && [ -f \"\$JARVIS_CHROMIUM\" ])"
env HOME="$H3" FAKE_STATE="$T/iso" bash -c "mkdir -p \"\$FAKE_STATE\"; . '$H3/.local/share/jarvis/windows/env.sh'; PATH='$FAKE':\$PATH; cd ~; jarvis-claude test -p hello" >/dev/null 2>&1
check "...jarvis-claude then calls Claude with --setting-sources \"\" (no settings files, so no other tool's hook fires)" "grep -q -- 'ARGS --setting-sources  -p hello' '$T/iso/claude.log'"
env HOME="$H3" bash -c ". '$H3/.local/share/jarvis/windows/env.sh'; jarvis-kit doctor" > "$T/doctor3.log" 2>&1
check "...jarvis-kit doctor: the missing hooks are a note, not something to fix" "grep -q \"hooks aren't in ~/.claude/settings.json: it was left alone\" '$T/doctor3.log' && ! grep -q 'claude-hooks.py install' '$T/doctor3.log'"
U3 > "$T/un3.log" 2>&1
check "uninstall: both files still byte for byte as they were" '[ "$(sums3)" = "$SUMS3" ]'
I3 --allow-claude-hooks --allow-claude-md > "$T/inst3b.log" 2>&1
check "with --allow-claude-hooks --allow-claude-md: Jarvis's entries added, the others' kept" "grep -q jarvis-session-hook '$H3/.claude/settings.json' && grep -q other-tool-gate '$H3/.claude/settings.json' && tr -d '\\r' < '$H3/.claude/CLAUDE.md' | grep -qx '@~/.config/jarvis/kit-rules.md'"
check "...and then the script that adds them is installed" "[ -f '$H3/.local/share/jarvis/mac/claude-hooks.py' ]"
crlf_all() { [ "$(tr -cd '\r' < "$1" | wc -c)" = "$(wc -l < "$1")" ]; }
check "...each file keeps its form: CRLF on every line, the accent as it was (not \\u00e9), its exact copy kept outside ~/.claude" 'crlf_all "$H3/.claude/settings.json" && crlf_all "$H3/.claude/CLAUDE.md" && grep -q "caf"$'"'"'\xc3\xa9'"'"' "$H3/.claude/settings.json" && ! grep -q u00e9 "$H3/.claude/settings.json" && [ -f "$H3/.local/share/jarvis-kit/pristine/.claude/settings.json" ] && [ "$(ls -A "$H3/.claude" | tr "\n" " ")" = "CLAUDE.md settings.json " ]'
check "...a Jarvis hook on a PC without Jarvis (settings.json copied over) does nothing instead of failing" 'grep -qF "[ -x \\\"\$f\\\" ] && \\\"\$f\\\" || true" "$H3/.claude/settings.json"'
U3 > "$T/un3b.log" 2>&1
check "...uninstall puts both back byte for byte" '[ "$(sums3)" = "$SUMS3" ] && grep -q "put ~/.claude/settings.json back exactly" "$T/un3b.log"'
I3 --allow-claude-hooks --allow-claude-md > "$T/inst3c.log" 2>&1
"$PYW" -c 'import json,sys; p=sys.argv[1]; d=json.loads(open(p,"rb").read().decode()); d["hooks"]["Stop"].append({"hooks":[{"type":"command","command":"added-later"}]}); open(p,"wb").write((json.dumps(d,indent=2,ensure_ascii=False)+"\n").replace("\n","\r\n").encode())' "$(cygpath -w "$H3/.claude/settings.json")"
printf 'a later rule\r\n' >> "$H3/.claude/CLAUDE.md"
U3 > "$T/un3c.log" 2>&1
check "changed by another tool after the install: uninstall takes out only Jarvis's lines, keeps the change and CRLF" '! grep -q jarvis- "$H3/.claude/settings.json" && grep -q added-later "$H3/.claude/settings.json" && grep -q other-tool-gate "$H3/.claude/settings.json" && crlf_all "$H3/.claude/settings.json" && printf "# My rules\r\n\r\n- keep it short\r\na later rule\r\n" | cmp -s - "$H3/.claude/CLAUDE.md"'
H4=$T/home4; mkdir -p "$H4/.local/bin"; echo 'mine' > "$H4/.local/bin/jarvis-do"
env HOME="$H4" bash "$KIT/install.sh" --yes --no-setup-voice --name Sam --modules core > "$T/inst4.log" 2>&1; rc4=$?
check "a file in your home that Jarvis didn't put there: install refuses and writes nothing" '[ "$rc4" != 0 ] && grep -q "nothing installed" "$T/inst4.log" && [ "$(cat "$H4/.local/bin/jarvis-do")" = mine ] && [ "$(cd "$H4" && find . -type f | tr "\n" " ")" = "./.local/bin/jarvis-do " ]'
env HOME="$H4" bash "$KIT/install.sh" --yes --no-setup-voice --name Sam --modules core --allow-replace > "$T/inst4b.log" 2>&1
env HOME="$H4" bash -c ". '$H4/.local/share/jarvis/windows/env.sh'; jarvis-kit uninstall --yes" > "$T/un4.log" 2>&1
check "...with --allow-replace it is backed up first, and uninstall puts it back" '[ "$(cat "$H4/.local/bin/jarvis-do")" = mine ]'

echo "== 10. Jarvis Chat for Windows (no Qt here: nothing is built, copied or downloaded)"
CHAT=$KIT/modules/desktop/apps/jarvis-chat
H5=$T/home5; mkdir -p "$H5"
A5() { env HOME="$H5" JARVIS_KIT_APPS_TEST=1 JARVIS_CHAT_DEST="$T/chat-dest" "$@" bash "$KIT/bin/jarvis-kit" apps; }
A5 QTDIR="$(cygpath -w "$T/no-qt")" > "$T/apps-noqt.log" 2>&1; rc5=$?
check "jarvis-kit apps without Qt, in a test: never downloads the ready-made window, copies nothing" '[ "$rc5" != 0 ] && grep -q "no Qt for MinGW here" "$T/apps-noqt.log" && grep -q "never download" "$T/apps-noqt.log" && [ ! -e "$T/chat-dest" ]'
FQ=$T/fake-qt; mkdir -p "$FQ/6.8.3/mingw_64/bin" "$FQ/Tools/mingw1310_64/bin"
for f in 6.8.3/mingw_64/bin/qmake.exe 6.8.3/mingw_64/bin/windeployqt.exe Tools/mingw1310_64/bin/mingw32-make.exe Tools/mingw1310_64/bin/g++.exe; do : > "$FQ/$f"; done
check "bin/build-windows --check finds Qt and Qt's own MinGW next to it" "QTDIR='$(cygpath -w "$FQ/6.8.3/mingw_64")' sh '$CHAT/bin/build-windows' --check | grep -q 'mingw1310_64'"
A5 QTDIR="$(cygpath -w "$FQ/6.8.3/mingw_64")" > "$T/apps-fail.log" 2>&1; rc5=$?
check "...a build that fails says so with its log, and copies nothing into place" '[ "$rc5" != 0 ] && grep -q "didn.t build (log:" "$T/apps-fail.log" && [ ! -e "$T/chat-dest" ] && [ ! -e "$T/chat-dest.new" ]'
# The ready-made window (the kit's prerelease zip) on a PC without Qt: a stand-in zip here, made with Windows' own tar.
mkdir -p "$T/zipsrc/Jarvis Chat" && echo stand-in > "$T/zipsrc/Jarvis Chat/jarvis-chat.exe"
(cd "$T/zipsrc" && /c/Windows/System32/tar.exe -a -c -f chat.zip "Jarvis Chat")
ZSUM=$(sha256sum "$T/zipsrc/chat.zip" | cut -d' ' -f1)
A5 QTDIR="$(cygpath -w "$T/no-qt")" JARVIS_CHAT_ZIP="$T/zipsrc/chat.zip" JARVIS_CHAT_ZIP_SHA256=0000 > "$T/apps-badzip.log" 2>&1; rc5=$?
check "without Qt, a zip that isn't the one the kit expects (sha256) is refused: nothing installed" '[ "$rc5" != 0 ] && grep -q "expects (sha256" "$T/apps-badzip.log" && [ ! -e "$T/chat-dest" ]'
A5 QTDIR="$(cygpath -w "$T/no-qt")" JARVIS_CHAT_ZIP="$T/zipsrc/chat.zip" JARVIS_CHAT_ZIP_SHA256="$ZSUM" > "$T/apps-zip.log" 2>&1; rc5=$?
check "...the right one is unpacked into place, and remembered as the prerelease it came from" '[ "$rc5" = 0 ] && [ "$(cat "$T/chat-dest/jarvis-chat.exe")" = stand-in ] && grep -q "^release windows-v1 $ZSUM\$" "$H5/.local/share/jarvis-kit/apps/jarvis-chat.built" && [ ! -e "$T/chat-dest.new" ]'
A5 QTDIR="$(cygpath -w "$T/no-qt")" JARVIS_CHAT_ZIP="$T/zipsrc/chat.zip" JARVIS_CHAT_ZIP_SHA256="$ZSUM" > "$T/apps-zip2.log" 2>&1; rc5=$?
check "...run again: up to date, nothing fetched; and the kit pins a real sha256 for the prerelease" '[ "$rc5" = 0 ] && grep -q "up to date" "$T/apps-zip2.log" && grep -Eq "^WIN_CHAT_SHA256=[0-9a-f]{64}\$" "$KIT/bin/jarvis-kit"'
# Jarvis Chat running from the folder it would replace: refused (a stand-in program holds the .exe); one running from
# somewhere else (yours, while these tests run) doesn't count: the checks above ran with it open.
cp /usr/bin/sleep.exe "$T/chat-dest/jarvis-chat.exe" && { "$T/chat-dest/jarvis-chat.exe" 20 & sp=$!; sleep 1; }
rm -f "$H5/.local/share/jarvis-kit/apps/jarvis-chat.built"   # so it would install again
A5 QTDIR="$(cygpath -w "$T/no-qt")" JARVIS_CHAT_ZIP="$T/zipsrc/chat.zip" JARVIS_CHAT_ZIP_SHA256="$ZSUM" > "$T/apps-open.log" 2>&1; rc5=$?
kill $sp 2>/dev/null; wait $sp 2>/dev/null
check "...while that copy of Jarvis Chat is running, it isn't replaced: close it first" '[ "$rc5" != 0 ] && grep -q "Jarvis Chat is open" "$T/apps-open.log"'
check "the window's icon and version go into the .exe; the file dialog comes through Qt Widgets there (no D-Bus portal)" "grep -q 'RC_ICONS = \$\$PWD/windows/jarvis-chat.ico' '$CHAT/jarvis-chat.pro' && [ -s '$CHAT/windows/jarvis-chat.ico' ] && grep -A4 'else:win32' '$CHAT/jarvis-chat.pro' | grep -q dialogfilepicker"
check "Controls and Guide on Windows: only the switches that work there, and the Win+Alt keys (Portuguese too)" "grep -A1 'ifdef Q_OS_WIN' '$CHAT/src/main.cpp' | grep -q 'isWindows\", true' && [ \"\$(grep -c 'visible: !isMac && !isWindows' '$CHAT/src/ControlsView.qml')\" -ge 7 ] && grep -q 'Win+Alt+. stops it talking' '$CHAT/src/GuideView.qml' && grep -q 'Win+Alt+. para' '$CHAT/src/i18n/pt.json'"
# How the window starts the kit's scripts on Windows: platform_win.cpp's own bash line, run here the way the window runs
# it (a Windows program starting Git Bash with only Windows' PATH), with arguments Git Bash would change on a command line.
cat > "$T/args.sh" <<'SHEOF'
#!/bin/bash
for a in "$@"; do printf '<%s>\n' "$a"; done
command -v sed
SHEOF
chmod +x "$T/args.sh"
cat > "$T/runner.py" <<'PYEOF'
import os, re, subprocess, sys
src, bash, script = sys.argv[1:4]
text = open(src, encoding="utf-8").read()
block = re.search(r'kRunArguments =\s*((?:"(?:[^"\\]|\\.)*"\s*)+);', text).group(1)
run = "".join(p.encode().decode("unicode_escape") for p in re.findall(r'"((?:[^"\\]|\\.)*)"', block))
args = [script, "don't", "*.md", "two\nlines", 'say "hi" \\ there', ""]
env = {k: os.environ[k] for k in ("SYSTEMROOT", "USERPROFILE", "TEMP", "TMP") if k in os.environ}
env["PATH"] = os.environ["SYSTEMROOT"] + "\\System32"
env["JARVIS_CHAT_ARGC"] = str(len(args))
env.update({f"JARVIS_CHAT_ARG{i}": a for i, a in enumerate(args)})
out = subprocess.run([bash, "-c", run], env=env, capture_output=True).stdout.decode()
want = "".join(f"<{a}>\n" for a in args[1:]) + "/usr/bin/sed\n"
sys.exit(0 if out == want else 1)
PYEOF
BASHW=$(cygpath -w /usr/bin/bash.exe)
check "a kit script started by the window gets its arguments exactly (a ', a *, a new line, quotes, an empty one) and Git's tools" "'$PYW' '$(cygpath -w "$T/runner.py")' '$(cygpath -w "$CHAT/src/platform_win.cpp")' '$BASHW' '$T/args.sh'"

echo "== your own setup"
check "your real ~/.claude/settings.json and CLAUDE.md are exactly as before" "[ \"\$(real_sums)\" = '$REAL_BEFORE' ]"
check "no task was added to Task Scheduler's Jarvis folder" "[ \"\$(schtasks.exe //Query //FO CSV //NH 2>/dev/null | grep -ci '\\\\Jarvis\\\\' || true)\" = '$TASKS_BEFORE' ]"

echo; echo "windows: $pass passed, $fail failed, $skip skipped"
[ "$fail" = 0 ]
