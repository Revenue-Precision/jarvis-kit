#!/usr/bin/env bash
# tests/mac.sh — Jarvis for Mac, as far as it can be checked without a Mac.
#
# Installs into a throwaway HOME while pretending to be macOS (JARVIS_OS_OVERRIDE=Darwin), with small fakes for the
# commands only a Mac has (launchctl, osascript, hs, claude, whisper-cli, sox). Nothing touches your real HOME or session.
# It proves: what gets installed and what is left out; that the kit's scripts start through the Mac launcher; the
# stand-ins for the Linux commands (flock, setsid, systemd-run, systemctl, notify-send); every unit file turned into a
# valid LaunchAgent; the Claude Code hooks, session list, Needs-you list, approvals and routines; the voice path's Mac
# prompt and speech-to-text; uninstall putting your own files back; and (with the lupa Python package) the Hammerspoon
# Lua itself against a mock of Hammerspoon (tests/mac/lua_check.py).
# What it can't prove: what a real Mac draws and allows. docs/MAC.md lists the checks to do there.
#
#   tests/mac.sh            run everything
#   JARVIS_TEST_KEEP=1 ...  keep the throwaway folder (its path is printed)
#   HAMMERSPOON_SRC=<a checkout of github.com/Hammerspoon/hammerspoon> ...   also check every Hammerspoon name and
#                           table key the Lua uses against Hammerspoon's own documented API (tests/mac/hs_api_check.py)
set -uo pipefail
# Everything here is a team install (work module, kit rules, automatic updates, folder trust), as every install was
# before the choice existed. tests/mac/checks_outside.sh installs the other kind, an outside install.
export JARVIS_TEAM=1
# Started from inside Claude Code (the sweep's `claude -p`), CLAUDE_CODE_ENTRYPOINT=sdk-cli would make the session and
# permission hooks under test treat every pretend session as a headless job: start from no Claude session.
for _v in $(compgen -e | grep -E '^CLAUDE'); do unset "$_v"; done
export PYTHONDONTWRITEBYTECODE=1   # the Lua checks import tests/mac/luaenv.py: no __pycache__ left in the kit
KIT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
. "$KIT/tests/lib.sh"
T=$(mktemp -d "${TMPDIR:-/tmp}/jarvis-mac-test.XXXXXX"); H=$T/home; FAKE=$T/fake; mkdir -p "$H" "$FAKE"
trap '[ -n "${JARVIS_TEST_KEEP:-}" ] && echo "kept: $T" || rm -rf "${T:?}"' EXIT
pass=0; fail=0
check() { if eval "$2" >/dev/null 2>&1; then pass=$((pass+1)); echo "  PASS $1"; else fail=$((fail+1)); echo "  FAIL $1"; fi; }
waitfor() { local _i; for _i in $(seq 40); do eval "$1" >/dev/null 2>&1 && return 0; sleep 0.15; done; return 1; }   # for what happens in the background: up to 6 s
B=$H/.local/bin; MS=$H/.local/share/jarvis/mac; ST=$H/.local/state/jarvis

# ---------------------------------------------------------------- fakes for Mac-only commands
cat > "$FAKE/launchctl" <<'EOF'
#!/bin/bash
# records calls; keeps a list of "loaded" labels so print/bootstrap/bootout behave
L=${FAKE_STATE:?}/launchctl.loaded; touch "$L"; echo "$*" >> "$FAKE_STATE/launchctl.log"
case $1 in
  bootstrap) [ -e "$FAKE_STATE/launchd-refuses" ] && { echo "Bootstrap failed: 5: Input/output error" >&2; exit 5; }   # switched off under Login Items, or no desktop session
             lab=$(python3 -c 'import plistlib,sys;print(plistlib.load(open(sys.argv[1],"rb"))["Label"])' "$3") || exit 5
             grep -qxF "$lab" "$L" && exit 37; echo "$lab" >> "$L" ;;
  bootout)   lab=${2##*/}; grep -qxF "$lab" "$L" || exit 3; grep -vxF "$lab" "$L" > "$L.n"; mv "$L.n" "$L" ;;
  print)     lab=${2##*/}; grep -qxF "$lab" "$L" || exit 113; echo "state = running" ;;
  kickstart) lab=${@: -1}; lab=${lab##*/}; grep -qxF "$lab" "$L" ;;
esac
EOF
cat > "$FAKE/osascript" <<'EOF'
#!/bin/bash
echo "$*" >> "${FAKE_STATE:?}/osascript.log"; exit 0
EOF
cat > "$FAKE/claude" <<'EOF'
#!/bin/bash
# a stand-in for Claude Code: logs how it was called, answers by what the prompt looks like
in=""; [ -t 0 ] || in=$(cat)
{ echo "ARGS $*"; echo "STDIN ${in:0:200}"; } >> "${FAKE_STATE:?}/claude.log"
all="$* $in"
case $all in
  *"auth status"*) echo '{"loggedIn": true}'; exit 0 ;;
  *"Turn this sentence into a recurring job"*) res='{"name":"Chase invoices","task":"Chase late invoices in Gmail and list who has not paid","type":"calendar","calendar":["Mon *-*-* 09:00"],"when":"every Monday at 09:00","weekends":false,"cwd":""}' ;;
  *"voice-command assistant"*) res="Opened Safari." ;;
  *"delegated job"*) res=$'SPOKEN: The job is done.\n---\n# Report\nAll good.' ;;
  *) res="ok" ;;
esac
jq -cn --arg r "$res" '{type:"result", subtype:"success", is_error:false, result:$r, total_cost_usd:0.001, duration_ms:5, usage:{input_tokens:1, output_tokens:1}, modelUsage:{"claude-haiku-5-5":{}}}'
EOF
cat > "$FAKE/whisper-cli" <<'EOF'
#!/bin/bash
echo "$*" >> "${FAKE_STATE:?}/whisper.log"; echo " Open Safari. [BLANK_AUDIO]"
EOF
cat > "$FAKE/hs" <<'EOF'
#!/bin/bash
# a stand-in for Hammerspoon's command line: answers the one call jarvis-mac makes.
# Like the real one it reads ALL of its input when that isn't a terminal (and would run it as Lua): a caller that
# hands it a loop's input loses the rest of the loop.
[ -t 0 ] || cat >/dev/null
echo "$*" >> "${FAKE_STATE:?}/hs.log"
req=$(sed -n "s/.*cli('\([^']*\)').*/\1/p" <<<"$*" | base64 -d 2>/dev/null)
jq -c '[.verb] + .args' <<<"$req" >> "$FAKE_STATE/hs.verbs" 2>/dev/null   # what was asked, readable
case $(jq -r .verb <<<"$req" 2>/dev/null) in
  ping) echo '{"ok":true,"result":"pong"}' ;;
  active) echo '{"ok":true,"result":{"id":11,"app":"Safari","title":"Invoices","pid":0}}' ;;
  explode) echo '{"ok":false,"error":"it broke"}' ;;
  shortcut) echo '{"ok":true,"result":"⌃⌥⇧P"}' ;;
  hud) if [ -e "$FAKE_STATE/no-island" ]; then echo '{"ok":false,"error":"the island is switched off"}'; else echo '{"ok":true,"result":"ok"}'; fi ;;
  slow) echo "error communicating with Hammerspoon: receive timeout" >&2; exit 69 ;;   # what hs says when Hammerspoon is still busy
  chatty) echo "something Hammerspoon printed meanwhile"; echo '{"ok":true,"result":"the answer"}'; echo "and a line after it" ;;
  *) echo '{"ok":true,"result":"ok"}' ;;
esac
EOF
for f in sox pmset open pbcopy screencapture shortcuts sys-say; do printf '#!/bin/bash\necho "%s $*" >> "${FAKE_STATE:?}/misc.log"; exit 0\n' "$f" > "$FAKE/$f"; done
printf '#!/bin/bash\necho "copied text here"\n' > "$FAKE/pbpaste"
chmod +x "$FAKE"/*
export FAKE_STATE=$T/fakestate; mkdir -p "$FAKE_STATE"
# Jarvis's say ends in macOS's own say (/usr/bin/say) when no stand-in is named. On a real Mac that speaks out loud
# ("I need your OK. Send the invoice to Acme?"), so every test gets a quiet one; a check that wants its own still names it.
printf '#!/bin/bash\necho "say $*" >> "%s/said.log"; exit 0\n' "$FAKE_STATE" > "$FAKE/quiet-say"
chmod +x "$FAKE/quiet-say"; export JARVIS_MAC_SAY=$FAKE/quiet-say JARVIS_SYSTEM_SAY=$FAKE/quiet-say
M() { env HOME="$H" JARVIS_OS_OVERRIDE=Darwin PATH="$FAKE:$PATH" JARVIS_HS="$FAKE/hs" "$@"; }   # run something "on the Mac"

# ---------------------------------------------------------------- 1. dry run
echo "1. Dry run on a pretend Mac"
mkdir -p "$H/.hammerspoon" "$H/.claude"
printf -- '-- my own Hammerspoon config\nhs.hotkey.bind({"cmd"}, "y", function() end)\n' > "$H/.hammerspoon/init.lua"
printf '{\n  "model": "opus",\n  "hooks": {"Stop": [{"hooks": [{"type": "command", "command": "afplay /System/Library/Sounds/Glass.aiff"}]}]}\n}\n' > "$H/.claude/settings.json"
cp "$H/.hammerspoon/init.lua" "$T/init.lua.orig"; cp "$H/.claude/settings.json" "$T/settings.json.orig"
before=$(cd "$H" && find . -type f | sort | xargs sha256sum | sha256sum)
M "$KIT/install.sh" --yes --dry-run --name Sam > "$T/dry.log" 2>&1; rc=$?
check "dry run exits 0" "[ $rc = 0 ]"
check "dry run says what it would do to Hammerspoon and the hooks" "grep -q 'hammerspoon/init.lua' '$T/dry.log' && grep -q 'settings.json' '$T/dry.log'"
check "dry run changes nothing" "[ \"\$(cd '$H' && find . -type f | sort | xargs sha256sum | sha256sum)\" = '$before' ]"

# ---------------------------------------------------------------- 2. install
echo "2. Install (core, agents, work + mac)"
# the "terminal" this install is run from has tools in folders Hammerspoon and launchd never see (and some junk)
M env JARVIS_TERMINAL_PATH="/opt/tools/bin:relative/bin:$MS/shims:$FAKE:/opt/tools/bin:/usr/bin" "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install.log" 2>&1; rc=$?
check "install exits 0" "[ $rc = 0 ]"
check "the installer remembers the terminal's folders for the keys and background jobs (real folders, once each)" "[ \"\$(cat '$H/.config/jarvis/mac-path')\" = '/opt/tools/bin:$FAKE:/usr/bin' ] && grep -qxF 'file $H/.config/jarvis/mac-path' '$H/.local/share/jarvis-kit/manifest'"
check "the closing notes point at the set-up window and write the keys the Mac way" "grep -q 'A window called Jarvis' '$T/install.log' && grep -q '⌃⌥V' '$T/install.log' && grep -q 'Background Items Added' '$T/install.log' && ! grep -q 'CTRL+OPTION' '$T/install.log' && grep -q 'FIRST-10-MINUTES-MAC.md' '$T/install.log'"
check "kit.env: this is a Mac, with the mac module" "grep -qx 'JARVIS_OS=\"mac\"' '$H/.config/jarvis/kit.env' && grep -qx 'JARVIS_MODULES=\"core agents work mac\"' '$H/.config/jarvis/kit.env'"
check "no Hyprland keys, no Omarchy plugins" "[ ! -e '$H/.config/hypr/jarvis-kit.lua' ] && [ ! -e '$H/.config/omarchy' ]"
check "Linux-only scripts are left out" "[ ! -e '$B/jarvis-crashfix' ] && [ ! -e '$B/jtask-menu' ] && [ ! -e '$B/jarvis-reply' ] && [ ! -e '$H/.config/systemd/user/jarvis-crashfix.service' ]"
check "the shared scripts are there" "[ -x '$B/jarvis-do' ] && [ -x '$B/jarvis-agent' ] && [ -x '$B/morning-brief' ] && [ -x '$B/jarvis-backlog' ] && [ -x '$B/jtask' ]"
check "the Mac's own commands are there" "[ -x '$B/jarvis-mac' ] && [ -x '$B/jarvis-needs' ] && [ -x '$B/jarvis-approve' ] && [ -x '$B/jarvis-routine' ] && [ -x '$B/jarvis-sessions' ] && [ -x '$B/jarvis-term' ]"
check "say is the Mac version (falls back to the Mac's voice)" "grep -q '/usr/bin/say' '$B/say' && ! grep -q pw-play '$B/say'"
check "jarvis-session is the Mac version (agents module)" "grep -q jarvis-term '$B/jarvis-session' && ! grep -q hyprctl '$B/jarvis-session'"
check "the persona knows it's a Mac" "grep -q \"Sam's personal assistant on this Mac\" '$H/.config/jarvis/persona.md' && grep -q 'Uses macOS' '$H/.config/jarvis/persona.md'"
check "voice shortcuts are the Mac ones" "grep -q 'jarvis-mac tile' '$H/.config/voice-command/shortcuts.md' && ! grep -q hyprctl '$H/.config/voice-command/shortcuts.md' && ! grep -q omarchy '$H/.config/voice-command/fast.tsv'"
check "no template placeholders left" "! grep -rIl '@@[A-Z_]*@@' '$H/.config' '$B' 2>/dev/null | grep -v backlog.example | grep ."
check "scripts start through the Mac launcher" "[ \"\$(head -1 '$B/jarvis-do')\" = '#!/bin/bash $MS/jrun' ] && [ \"\$(head -1 '$B/jtask')\" = '#!/bin/bash $MS/jrun-py' ]"
check "...and only their first line differs from the kit" "diff <(tail -n +2 '$B/jarvis-do') <(tail -n +2 '$KIT/modules/core/home/.local/bin/jarvis-do')"
n=0; bad=""
for f in "$B"/* "$MS"/shims/* "$MS/jrun" "$MS/jrun-py" "$MS/sysinfo"; do
  [ -f "$f" ] && [ ! -L "$f" ] || continue; n=$((n+1))
  case $(sed -n '1p' "$f") in
    *jrun-py|*python3) python3 - "$f" <<<'import sys; compile(open(sys.argv[1]).read(), sys.argv[1], "exec")' 2>/dev/null || bad="$bad $(basename "$f")" ;;
    *node) node --check "$f" 2>/dev/null || bad="$bad $(basename "$f")" ;;
    *) bash -n "$f" 2>/dev/null || bad="$bad $(basename "$f")" ;;
  esac
done
check "all $n installed scripts and stand-ins parse (bash -n / python / node)${bad:+:$bad}" "[ -z '$bad' ]"
check "the launcher and env file are valid for macOS's own bash 3.2 (no bash 4 syntax)" "! grep -nE 'declare -A|mapfile|\\$\\{[A-Za-z_]+(,,|\\^\\^?)\\}|&>>|\\|&' '$MS/env.sh' '$MS/jrun' '$MS/jrun-py' '$KIT/lib/mac-boot.sh' '$KIT/install-mac.sh'"
check "Hammerspoon: Jarvis's Lua is installed and loaded from init.lua" "[ -f '$H/.hammerspoon/jarvis/init.lua' ] && grep -qF 'pcall(require, \"jarvis\")' '$H/.hammerspoon/init.lua'"
check "...your own init.lua lines are still there, and it was backed up" "grep -q 'my own Hammerspoon config' '$H/.hammerspoon/init.lua' && grep -q '^backup $H/.hammerspoon/init.lua ' '$H/.local/share/jarvis-kit/manifest'"
check "Claude Code hooks added for every event" "[ \"\$(jq '[.hooks[][] | select(.hooks[].command | test(\"jarvis-session-hook\"))] | length' '$H/.claude/settings.json')\" = 9 ]"
check "...your own settings and hooks are untouched" "[ \"\$(jq -r .model '$H/.claude/settings.json')\" = opus ] && jq -e '.hooks.Stop | length == 2 and (.[0].hooks[0].command | test(\"afplay\"))' '$H/.claude/settings.json'"
M python3 "$MS/claude-hooks.py" install
check "installing the hooks twice adds nothing" "[ \"\$(jq '[.hooks[][] | select(.hooks[].command | test(\"jarvis-session-hook\"))] | length' '$H/.claude/settings.json')\" = 9 ]"
check "your mac.lua settings file is in place (and is valid Lua-looking)" "grep -q '^return {' '$H/.config/jarvis/mac.lua'"
check "the kit's unit files are installed as the schedule's source of truth" "[ -f '$H/.config/systemd/user/jarvis-eod.timer' ] && [ -f '$H/.config/systemd/user/jarvis-night.timer' ]"
check "kit rules linked for Claude" "grep -qF '@~/.config/jarvis/kit-rules.md' '$H/.claude/CLAUDE.md'"

# ---------------------------------------------------------------- 3. scripts run; stand-ins
echo "3. Scripts and the stand-ins for Linux commands"
check "a kit script runs (jtask through jrun-py)" "M '$B/jtask' add 'Pay the hosting invoice' | grep -q 'added #1' && M '$B/jtask' count | grep -qx 1"
check "the launcher puts the stand-ins first on PATH" "M /bin/bash -c '. \"$MS/env.sh\"; command -v flock' | grep -qx '$MS/shims/flock'"
check "env.sh does nothing on Linux" "[ -z \"\$(HOME='$H' /bin/bash -c 'unset JARVIS_OS_OVERRIDE; . \"$MS/env.sh\"; echo \"\${JARVIS_MAC_ENV:-}\${LC_CTYPE:-}\"')\" ]"
bare() { env -i HOME="$H" JARVIS_OS_OVERRIDE=Darwin PATH=/usr/bin:/bin:/usr/sbin:/sbin /bin/bash -c ". '$MS/env.sh'; $1"; }   # as Hammerspoon or launchd start things
check "started with a bare PATH (Hammerspoon, launchd), the terminal's folders are there too, after the kit's own" "bare 'echo \$PATH' | grep -q '^$MS/shims:.*:/usr/bin:/bin:/usr/sbin:/sbin:/opt/tools/bin:$FAKE:/usr/bin:/usr/local/bin\$'"
check "...so the keys and background jobs find a claude that only the terminal's PATH has" "[ \"\$(bare 'command -v claude')\" = '$FAKE/claude' ]"
if [ "$(uname -s)" = Darwin ]; then check "...and they get a UTF-8 locale (copy and paste keep é and ’)" "[ \"\$(bare 'echo \$LC_CTYPE')\" = en_US.UTF-8 ]"; fi
S=$MS/shims
check "flock: an fd lock holds, a second taker is refused" "( exec 9>'$T/l1'; '$S/flock' -n 9 && ! '$S/flock' -n '$T/l1' true )"
check "flock: the command runs under the lock and its exit code comes back" "'$S/flock' '$T/l2' sh -c 'exit 7'; [ \$? = 7 ]"
check "flock -w gives up after the wait" "( exec 9>'$T/l3'; '$S/flock' 9; s=\$(date +%s); ! '$S/flock' -w 1 '$T/l3' true && [ \$((\$(date +%s) - s)) -le 3 ] )"
"$S/setsid" -f sh -c "sleep 0.2; echo \$\$ > '$T/setsid.pid'"; sleep 0.6
check "setsid -f returns at once and the command carries on" "[ -s '$T/setsid.pid' ]"
PATHM="$MS/shims:$FAKE:$PATH"
env HOME="$H" PATH="$PATHM" systemd-run --user --quiet --unit=jarvis-focus-end --on-active=40s sh -c "echo fired > '$T/fired'"
sleep 0.5
check "systemd-run --on-active waits in the background (named job is listed)" "env HOME='$H' PATH='$PATHM' systemctl --user list-units 'jarvis-focus-*' | grep -q jarvis-focus-end && [ ! -e '$T/fired' ]"
check "...and systemctl stop cancels it" "env HOME='$H' PATH='$PATHM' systemctl --user stop jarvis-focus-end.timer && sleep 0.3 && ! env HOME='$H' PATH='$PATHM' systemctl --user is-active --quiet jarvis-focus-end.timer"
env HOME="$H" PATH="$PATHM" systemd-run --user --quiet --collect -E WHO=jarvis sh -c "echo \"ran as \$WHO\" > '$T/ran'"; sleep 0.6
check "systemd-run runs a detached job with -E variables" "grep -qx 'ran as jarvis' '$T/ran'"
check "systemd-run --scope runs the command in place" "[ \"\$(env HOME='$H' PATH='$PATHM' systemd-run --user --scope --collect -q echo inplace)\" = inplace ]"
env HOME="$H" PATH="$PATHM" systemd-run --user --quiet --unit=jarvis-job-test sh -c 'sleep 31317 & sleep 31318'; sleep 0.6
check "a running job is really running (the job and what it started)" "pgrep -f 'sleep 31317' && pgrep -f 'sleep 31318'"
env HOME="$H" PATH="$PATHM" systemctl --user stop jarvis-job-test.service; sleep 0.4
check "systemctl stop ends the job AND everything it started (jarvis-ctl pause --stop)" "! pgrep -f 'sleep 3131[78]'"
pkill -f 'sleep 3131[78]' 2>/dev/null
# notify-send: plain, with an id, and with buttons answered from the Needs-you list
check "notify-send -p prints an id; -r keeps it" "id=\$(M '$S/notify-send' -a Jarvis -p -t 1000 'Voice command' 'Listening…') && [ -n \"\$id\" ] && [ \"\$(M '$S/notify-send' -p -r \"\$id\" 'Voice command' 'Thinking')\" = \"\$id\" ]"
( M "$S/notify-send" -a Jarvis -t 20000 -A done="Done ✓" -A later="Not yet" "Doing this now?" "Pay the hosting invoice" > "$T/notify.out" ) &
for _ in $(seq 40); do ls "$ST"/notify/*.json >/dev/null 2>&1 && break; sleep 0.1; done
nid=$(M "$B/jarvis-needs" list --json | jq -r '.items[] | select(.kind=="notify") | .id')
check "a notification with buttons waits, and shows on the Needs-you list" "[ -n '$nid' ] && M '$B/jarvis-needs' list --json | jq -e '.items[0].actions | map(.key) == [\"done\",\"later\",\"dismiss\"]'"
M "$B/jarvis-needs" act "$nid" later; wait
check "...answering it there hands the key back to the waiting script" "grep -qx later '$T/notify.out' && [ -z \"\$(ls '$ST/notify' | grep -v next)\" ]"
( M "$S/notify-send" -a Jarvis -t 20000 -A open="Open" "Marketing" "The post is scheduled" > "$T/notify2.out" ) &
for _ in $(seq 50); do nid=$(M "$B/jarvis-needs" list --json | jq -r '.items[] | select(.kind=="notify") | .id'); [ -n "$nid" ] && break; sleep 0.1; done
M "$B/jarvis-needs" act "$nid" dismiss; wait
check "...Dismiss takes one notification off the list, and the waiting script hears no button" "[ ! -s '$T/notify2.out' ] && [ \"\$(M '$B/jarvis-needs' list --json | jq '[.items[] | select(.kind==\"notify\")] | length')\" = 0 ]"
# jarvis-needs show: where a click on a row lands (the Needs You widget). --print only says where; no Jarvis Chat here,
# so a session opens where it runs, a pull request in the browser, and the rest falls back to the tray
check "jarvis-needs show: a session that isn't a Jarvis Chat conversation opens where it runs" "M '$B/jarvis-needs' show session:0f0f0f0f-aaaa-4bbb-8ccc-121212121212 --print | grep -q 'jarvis-sessions open 0f0f0f0f-aaaa-4bbb-8ccc-121212121212$'"
check "...a pull request opens in the browser, and nothing to show falls back to the tray" "M '$B/jarvis-needs' show pr:https://example.com/pull/1 --print | grep -qx 'open https://example.com/pull/1' && M '$B/jarvis-needs' show --print | grep -q 'jarvis-mac tray$' && M '$B/jarvis-needs' show need:gone --print | grep -q 'jarvis-mac tray$'"
# Dismiss All Updates: one jarvis-needs per row, all at the same moment
pids=(); for i in $(seq 12); do M "$B/jarvis-needs" act "job:race-$i" dismiss 2> "$T/race-$i.err" & pids+=($!); done
rc=0; for p in "${pids[@]}"; do wait "$p" || rc=1; done
check "...dismissing many at once: none fails and none is lost" "[ $rc = 0 ] && ! cat '$T'/race-*.err | grep -q . && [ \"\$(jq '[keys[] | select(startswith(\"job:race-\"))] | length' '$ST/needs/seen.json')\" = 12 ]"
check "pw-record is sox" "M '$S/pw-record' --rate 16000 --channels 1 '$T/a.wav'; grep -q 'sox -q -d -r 16000 -c 1 -b 16 $T/a.wav' '$FAKE_STATE/misc.log'"
# the recorder keeps running after voice-command has gone: whoever waits for voice-command's output must not wait for it
printf '#!/bin/bash\nsleep 3\n' > "$T/slow-sox"; chmod +x "$T/slow-sox"; mkdir -p "$T/slowbin"; cp "$T/slow-sox" "$T/slowbin/sox"
# PATH starts with the kit's shims and JARVIS_MAC_ENV is set, so jrun's env.sh leaves it alone: otherwise it puts Homebrew's
# bin in front of the stand-in, the real sox records from the microphone and outlives the test.
s0=$(date +%s%N); env HOME="$H" JARVIS_OS_OVERRIDE=Darwin JARVIS_MAC_ENV=1 PATH="$H/.local/share/jarvis/mac/shims:$T/slowbin:$H/.local/bin:$FAKE:$PATH" JARVIS_HS="$FAKE/hs" "$B/voice-command" start 2>&1 | cat >/dev/null; took=$(( ($(date +%s%N) - s0) / 1000000 ))
check "hold-to-talk: starting to record hands back at once, with nothing left holding the caller's output (${took} ms)" "[ $took -lt 2000 ]"
M "$B/jarvis-dismiss" >/dev/null 2>&1; pkill -f "$T/slowbin/sox" 2>/dev/null; pkill -KILL -f "sox .*$H/.local/state/voice-command/" 2>/dev/null   # a real sox ignores a plain kill
check "macOS's own say keeps its options (say -v Daniel ...): Jarvis's say steps aside" "M env JARVIS_SYSTEM_SAY='$FAKE/sys-say' '$B/say' -v Daniel 'Build finished' && grep -qx 'sys-say -v Daniel Build finished' '$FAKE_STATE/misc.log'"
: > "$FAKE_STATE/misc.log"; M env JARVIS_SYSTEM_SAY="$FAKE/sys-say" "$B/say" "-- done --" >/dev/null 2>&1
check "...but one sentence that happens to start with a dash is Jarvis's to say (macOS's say would say nothing)" "! grep -q '^sys-say' '$FAKE_STATE/misc.log'"
mkdir -p "$ST"; M "$B/jarvis-hud" thinking "focus for 25 minutes"; touch "$ST/focus"; M "$B/say" "Focus on. 25 minutes."
check "in focus time or a call nothing is spoken, and the island stops saying thinking so the answer can show there" "[ \"\$(jq -r .state '$ST/hud.json')\" = idle ]"
rm -f "$ST/focus"
check "a title's leading emoji or arrow is dropped on a Mac (the notification has its icon already)" "[ \"\$(M env JARVIS_NOTIFY_SHIM_DRY=1 '$S/notify-send' '🤖 Research desks' started 2>&1)\" = '[notify-send] Research desks: started []' ] && M env JARVIS_NOTIFY_SHIM_DRY=1 '$S/notify-send' '5 → 6 done' x 2>&1 | grep -q '\] 5 → 6 done: x'"
check "grim -g is screencapture -R" "M '$S/grim' -g '10,20 300x400' '$T/s.png'; grep -q 'screencapture -x -R 10,20,300,400 $T/s.png' '$FAKE_STATE/misc.log'"

# ---------------------------------------------------------------- 4. launchd
echo "4. launchd agents from the kit's unit files"
conv=$(M python3 - "$MS" "$H" <<'PY'
import sys, plistlib, os
sys.path.insert(0, sys.argv[1]); import launchd as L
units = sorted(os.listdir(L.UNITS)); bad = []; n = 0
for base in sorted({L.base_of(u) for u in units if u.endswith(".service")}):
    trig = [u for u in units if L.base_of(u) == base and not u.endswith(".d")]
    try:
        d = plistlib.loads(L.plist_bytes(L.build(base, trig, path="/usr/bin:/bin"))); n += 1
        assert d["Label"] == "com.jarvis." + base and d["ProgramArguments"][0].startswith(sys.argv[2])
        if any(t.endswith(".timer") for t in trig):
            assert "StartCalendarInterval" in d or "StartInterval" in d, "timer without a schedule"
    except Exception as e:
        bad.append(f"{base}: {e}")
print(f"{n} {'; '.join(bad)}")
PY
)
check "every unit converts to a valid LaunchAgent (${conv%% *} units)${conv#* }" "[ -n '${conv%% *}' ] && [ '${conv%% *}' -gt 15 ] && [ -z '${conv#* }' ]"
cal() { M python3 "$MS/launchd.py" calendar "$1"; }
check "Mon..Fri 18:00 → five weekday entries" "[ \"\$(cal 'Mon..Fri 18:00' | jq -c '[.[] | [.Weekday,.Hour,.Minute]]')\" = '[[1,18,0],[2,18,0],[3,18,0],[4,18,0],[5,18,0]]' ]"
check "Mon..Fri 10,16:00 → 10:00 and 16:00 on each weekday (the Mac doctor's times)" "[ \"\$(cal 'Mon..Fri 10,16:00' | jq -c '[.[] | [.Weekday,.Hour,.Minute]] | .[0:2]')\" = '[[1,10,0],[1,16,0]]' ]"
# Two times written as HH:MM,HH:MM read as one hour with two minutes (10:00,16:00 is 10:00 and 10:16, for systemd too)
check "no Mac timer writes two times as HH:MM,HH:MM (write the hours as a list: 10,16:00)" "! grep -hE '^OnCalendar=.*[0-9]:[0-9]{2},[0-9]' '$KIT'/modules/mac/home/.config/systemd/user/*.timer"
check "*:0/5 → every five minutes" "[ \"\$(cal '*:0/5' | jq 'length')\" = 12 ]"
check "*-*-* 02:00:00 → daily at 02:00" "[ \"\$(cal '*-*-* 02:00:00' | jq -c .)\" = '[{\"Hour\":2,\"Minute\":0}]' ]"
check "an expression it can't honour is refused, not guessed" "! cal '2027-01-01 09:00' && ! cal 'Mon..Fri 9am'"
SC() { env HOME="$H" JARVIS_OS_OVERRIDE=Darwin PATH="$PATHM" FAKE_STATE="$FAKE_STATE" systemctl --user "$@"; }
SC enable --now jarvis-eod.timer brief-watch.service
P=$H/Library/LaunchAgents
check "systemctl enable --now writes and loads the agents" "[ -f '$P/com.jarvis.jarvis-eod.plist' ] && [ -f '$P/com.jarvis.brief-watch.plist' ] && grep -qx com.jarvis.jarvis-eod '$FAKE_STATE/launchctl.loaded'"
check "a long-running service is kept alive; a timer isn't run at load" "python3 -c \"
import plistlib; b=plistlib.load(open('$P/com.jarvis.brief-watch.plist','rb')); e=plistlib.load(open('$P/com.jarvis.jarvis-eod.plist','rb'))
assert b['KeepAlive'] == {'SuccessfulExit': False} and b['RunAtLoad'] is True
assert 'RunAtLoad' not in e and len(e['StartCalendarInterval']) == 5 and 'shims' in e['EnvironmentVariables']['PATH']\""
check "nothing is marked as a throttled background job: listeners are Interactive, timers standard; all get a UTF-8 locale" "python3 -c \"
import plistlib; b=plistlib.load(open('$P/com.jarvis.brief-watch.plist','rb')); e=plistlib.load(open('$P/com.jarvis.jarvis-eod.plist','rb'))
assert b['ProcessType'] == 'Interactive' and 'ProcessType' not in e
assert b['EnvironmentVariables']['LC_CTYPE'] == 'en_US.UTF-8' == e['EnvironmentVariables']['LC_CTYPE']\""
touch "$FAKE_STATE/launchd-refuses"
check "when launchd refuses a job, enabling it fails and says why (not a silent \"enabled\")" "! SC enable --now jarvis-night.timer 2>'$T/refused' && grep -q \"launchd didn't load com.jarvis.jarvis-night\" '$T/refused' && grep -q 'Login Items' '$T/refused'"
check "...and the other jobs named in the same command are still set up (one refusal used to drop the rest)" "! SC enable --now jarvis-night.timer jarvis-afternoon.timer 2>/dev/null && SC is-enabled --quiet jarvis-night.timer && SC is-enabled --quiet jarvis-afternoon.timer && [ -f '$P/com.jarvis.jarvis-afternoon.plist' ]"
rm -f "$FAKE_STATE/launchd-refuses"; SC disable jarvis-night.timer jarvis-afternoon.timer >/dev/null 2>&1
check "is-enabled / is-active agree" "SC is-enabled --quiet jarvis-eod.timer && SC is-active --quiet jarvis-eod.timer && ! SC is-enabled --quiet jarvis-night.timer"
check "list-timers shows the schedule" "SC list-timers | grep -q 'jarvis-eod.timer.*Mon..Fri 18:00'"
SC start jarvis-wake 2>/dev/null   # no suffix = .service, as jarvis-ctl and jarvis-privacy call it
check "start of a unit that isn't enabled loads it for this login only (not in LaunchAgents)" "[ ! -e '$P/com.jarvis.jarvis-wake.plist' ] && grep -qx com.jarvis.jarvis-wake '$FAKE_STATE/launchctl.loaded' && SC is-active --quiet jarvis-wake"
env HOME="$H" JARVIS_OS_OVERRIDE=Darwin PATH="$PATHM" FAKE_STATE="$FAKE_STATE" "$B/jarvis-ctl" set gestures on 2> "$T/ctl-gestures-unset.err"; grc=$?
# before setup-gestures it must refuse with the command to run and switch nothing on (it would fail every 10 s); checked with the next one
grefused=no; [ $grc != 0 ] && grep -q 'jarvis-kit setup-gestures' "$T/ctl-gestures-unset.err" && ! SC is-enabled --quiet jarvis-gestures.service && [ ! -e "$P/com.jarvis.jarvis-gestures.plist" ] && grefused=yes
mkdir -p "$H/.local/share/jarvis-gestures/venv/bin" "$H/.local/share/jarvis-wake/venv/bin"   # stand-ins for what setup-gestures / setup-wake make
printf '#!/bin/sh\nexit 0\n' > "$H/.local/share/jarvis-gestures/venv/bin/python"; cp "$H/.local/share/jarvis-gestures/venv/bin/python" "$H/.local/share/jarvis-wake/venv/bin/python"
chmod +x "$H/.local/share/jarvis-gestures/venv/bin/python" "$H/.local/share/jarvis-wake/venv/bin/python"
env HOME="$H" JARVIS_OS_OVERRIDE=Darwin PATH="$PATHM" FAKE_STATE="$FAKE_STATE" "$B/jarvis-ctl" set gestures on
check "jarvis-ctl set gestures on refuses before setup-gestures, then enables its agent (the panel's switches work)" "[ $grefused = yes ] && SC is-enabled --quiet jarvis-gestures.service && [ -f '$P/com.jarvis.jarvis-gestures.plist' ]"
env HOME="$H" JARVIS_OS_OVERRIDE=Darwin PATH="$PATHM" FAKE_STATE="$FAKE_STATE" "$B/jarvis-ctl" set gestures off
check "...and off removes it" "! SC is-enabled --quiet jarvis-gestures.service && [ ! -e '$P/com.jarvis.jarvis-gestures.plist' ]"
SC stop jarvis-wake.service; SC disable --now jarvis-eod.timer
check "stop and disable --now unload and remove" "! grep -qx com.jarvis.jarvis-wake '$FAKE_STATE/launchctl.loaded' && [ ! -e '$P/com.jarvis.jarvis-eod.plist' ] && ! grep -qx com.jarvis.jarvis-eod '$FAKE_STATE/launchctl.loaded'"
check "a unit that isn't installed is an error" "! SC enable --now jarvis-crashfix.service"

# ---------------------------------------------------------------- 5. sessions, Needs you, approvals
echo "5. Claude Code sessions, Needs you, approvals"
# a stand-in for the interactive claude process the hook belongs to (Claude Code tells its hooks its pid in CLAUDE_PID)
( sleep 3000 >/dev/null 2>&1 & echo $! > "$T/claude-standin.pid" )   # not a job of this shell: a bare `wait` below must not wait for it
CLP=$(cat "$T/claude-standin.pid"); trap 'kill $CLP 2>/dev/null; [ -n "${JARVIS_TEST_KEEP:-}" ] && echo "kept: $T" || rm -rf "${T:?}"' EXIT
hook() { jq -cn --arg e "$1" --arg s "${3:-sess-1}" --argjson x "${2:-{\}}" '{session_id:$s, hook_event_name:$e, cwd:"/tmp/acme-site", transcript_path:"/nonexistent.jsonl"} + $x' | M env CLAUDE_PID="$CLP" "$B/jarvis-session-hook"; }
hook SessionStart '{"session_title":"Billing agent"}'; hook UserPromptSubmit '{"prompt":"fix the invoice total"}'
check "a session shows as working after a prompt" "[ \"\$(jq -r .state '$ST/sessions/sess-1.json')\" = working ] && M '$B/jarvis-sessions' --json | jq -e '.[0] | .live and .title == \"Billing agent\" and .state == \"working\"'"
hook PermissionRequest '{"tool_name":"Bash","tool_input":{"command":"rm -rf node_modules","description":"Remove node_modules"}}'
check "a permission request puts it on the Needs-you list with what it wants" "M '$B/jarvis-needs' list --json | jq -e '.items[] | select(.kind==\"session\") | .title == \"Billing agent needs you\" and (.detail | test(\"Wants to use Bash: Remove node_modules\"))'"
check "the voice sentence names it" "M '$B/jarvis-needs' say | grep -q 'Billing agent needs you'"
check "its button is written the Mac way (Open Session)" "M '$B/jarvis-needs' list --json | jq -e '.items[] | select(.kind==\"session\") | .actions[0].label == \"Open Session\"'"
hook PreToolUse '{"tool_name":"Bash"}'
check "once it carries on, it's off the list" "[ \"\$(M '$B/jarvis-needs' list --json | jq '[.items[] | select(.kind==\"session\")] | length')\" = 0 ]"
hook Stop '{"last_assistant_message":"Fixed: the total now includes VAT."}'
check "a short turn that finishes isn't news" "[ \"\$(jq -r .state '$ST/sessions/sess-1.json')\" = done ] && [ \"\$(M '$B/jarvis-needs' count)\" = 0 ]"
jq '.turn_secs = 600' "$ST/sessions/sess-1.json" > "$T/s.json" && mv "$T/s.json" "$ST/sessions/sess-1.json"
check "a long turn that finishes is, with what it said" "M '$B/jarvis-needs' list --json | jq -e '.items[0] | .title == \"Billing agent has finished\" and (.detail | test(\"includes VAT\"))'"
M "$B/jarvis-needs" act session:sess-1 dismiss
check "dismissing it clears it for good" "[ \"\$(M '$B/jarvis-needs' count)\" = 0 ]"
CLAUDE_CODE_ENTRYPOINT=sdk-cli hook SessionStart '{}' sess-bg; CLAUDE_CODE_ENTRYPOINT=sdk-cli hook Stop '{}' sess-bg
check "background runs (claude -p) aren't tracked as sessions" "[ ! -e '$ST/sessions/sess-bg.json' ]"
hook SessionEnd '{}'
check "a session that ends is gone" "[ ! -e '$ST/sessions/sess-1.json' ]"
check "the hook never prints or fails, even on rubbish" "out=\$(echo 'not json' | M '$B/jarvis-session-hook'; echo rc=\$?) && [ \"\$out\" = rc=0 ]"
for ans in approve reject; do
  ( M "$B/jarvis-approve" --timeout 1 "Send the quote to Acme (3 seats)?" --detail "Draft: Hi Dana, ..." > "$T/approve.$ans" 2>&1; echo "rc=$?" >> "$T/approve.$ans" ) &
  for _ in $(seq 50); do id=$(M "$B/jarvis-needs" list --json | jq -r '.items[] | select(.kind=="approval") | .id'); [ -n "$id" ] && break; sleep 0.1; done
  [ $ans = approve ] && check "an approval is on the list with Approve and Reject, most pressing first" "M '$B/jarvis-needs' list --json | jq -e '.items[0] | .kind == \"approval\" and (.actions | map(.key) == [\"approve\",\"reject\"]) and (.detail | test(\"Hi Dana\"))'"
  M "$B/jarvis-needs" act "$id" $ans; wait
done
check "jarvis-approve: Approve → exit 0" "grep -qx approved '$T/approve.approve' && grep -qx rc=0 '$T/approve.approve'"
check "jarvis-approve: Reject → exit 1" "grep -qx rejected '$T/approve.reject' && grep -qx rc=1 '$T/approve.reject'"
# an approval with a draft and an attachment: look at the real thing first (Open, Show in Finder), nothing answered by it.
# `open` is a stand-in that only writes down what it was asked, so the test never opens anything on the person's Mac.
mkdir -p "$T/openstub"; printf '#!/bin/sh\necho "$*" >> "%s/open.log"\n' "$T" > "$T/openstub/open"; chmod +x "$T/openstub/open"
printf 'Hi Dana,\n%s\n' "$(head -c 2500 /dev/zero | tr '\0' x)" > "$T/ap-draft.md"; head -c 90000 /dev/zero > "$T/ap-quote.pdf"; printf '#!/bin/sh\necho x\n' > "$T/ap-tool.command"
( M env PATH="$T/openstub:$PATH" "$B/jarvis-approve" --timeout 1 "Send the quote to Acme?" --file "$T/ap-draft.md" --attach "$T/ap-quote.pdf" --attach "$T/ap-tool.command" > "$T/approve.files" 2>&1; echo "rc=$?" >> "$T/approve.files" ) &
for _ in $(seq 50); do aid=$(M "$B/jarvis-needs" list --json | jq -r '.items[] | select(.kind=="approval") | .id'); [ -n "$aid" ] && break; sleep 0.1; done
M "$B/jarvis-needs" list --json > "$T/approve.files.json"
check "an approval with a draft and attachments: the card says what is attached, with names and sizes" "jq -e '.items[0].detail | startswith(\"Attached: ap-draft.md (2.5 KB), ap-quote.pdf (88 KB), ap-tool.command (\")' '$T/approve.files.json'"
check "...Approve and Reject stay first; Open for the draft and the PDF and Show in Finder follow, none for a program" "jq -e '.items[0].actions | map(.key) == [\"approve\",\"reject\",\"open\",\"open:1\",\"reveal\"]' '$T/approve.files.json'"
check "...a draft cut at 1,500 characters says so" "jq -e '.items[0].detail | contains(\"the first 1,500 characters\")' '$T/approve.files.json'"
check "...the phone page never gets the Open buttons (they carry hide)" "jq -e '[.items[0].actions[] | select(.key | test(\"^(open|reveal)\")) | .hide] | all' '$T/approve.files.json'"
M env PATH="$T/openstub:$PATH" "$B/jarvis-needs" act "$aid" open; M env PATH="$T/openstub:$PATH" "$B/jarvis-needs" act "$aid" open:1; M env PATH="$T/openstub:$PATH" "$B/jarvis-needs" act "$aid" reveal
M env PATH="$T/openstub:$PATH" "$B/jarvis-needs" act "$aid" open:2 >/dev/null 2>&1; rcprog=$?
for _ in $(seq 50); do [ "$(wc -l < "$T/open.log" 2>/dev/null || echo 0)" -ge 3 ] && break; sleep 0.1; done   # the Mac's `open` is started apart
check "Open opens the draft, then the PDF; Show in Finder reveals the draft" "grep -qx -e '-- .*ap-draft.md' '$T/open.log' && grep -qx -e '-- .*ap-quote.pdf' '$T/open.log' && grep -qx -e '-R -- .*ap-draft.md' '$T/open.log'"
check "a file that would start a program is refused, and nothing was run" "[ $rcprog = 1 ] && ! grep -q 'ap-tool.command' '$T/open.log'"
check "looking at the files answers nothing: the approval is still waiting" "M '$B/jarvis-needs' list --json | jq -e --arg id '$aid' '.items | map(.id) | index(\$id) != null'"
M "$B/jarvis-needs" act "$aid" approve; wait
check "...and Approve then answers it" "grep -qx approved '$T/approve.files' && grep -qx rc=0 '$T/approve.files'"
M "$B/jarvis-notify" --level decision --title "Pricing agent needs a decision" --source pricing "Team plan at 40 or 45?" 2>/dev/null
check "an agent's decision (jarvis-notify --level decision) lands on the list" "M '$B/jarvis-needs' list --json | jq -e '.items[] | select(.kind==\"decision\") | .detail == \"Team plan at 40 or 45?\"'"
M "$B/jarvis-needs" clear; did=$(M "$B/jarvis-needs" list --json | jq -r '.items[] | select(.kind=="decision") | .id'); [ -n "$did" ] && M "$B/jarvis-needs" act "$did" dismiss
check "the list empties" "[ \"\$(M '$B/jarvis-needs' count)\" = 0 ]"

# ---------------------------------------------------------------- 6. jobs, routines
echo "6. Background jobs and routines"
jid=$(M "$B/jarvis-do" --quiet --wait "Find the cheapest train to Lisbon");
check "a background job runs (fake Claude) and writes its report" "jq -e '.status == \"done\" and .spoken == \"The job is done.\"' '$H/.local/share/jarvis/jobs/$jid/job.json' && grep -q 'All good' '$H/.local/share/jarvis/jobs/$jid/result.md'"
check "on a Mac the job is told to ask before anything that can't be undone, and may use jarvis-approve" "grep -q 'ask with jarvis-approve' '$H/.local/share/jarvis/jobs/$jid/prompt.txt' && grep -q 'Bash(jarvis-approve:\\*)' '$FAKE_STATE/claude.log' && grep -q 'brew install <formula>' '$H/.local/share/jarvis/jobs/$jid/prompt.txt'"
check "a finished job shows on the Needs-you list until read" "M '$B/jarvis-needs' list --json | jq -e '.items[] | select(.id == \"job:$jid\") | .kind == \"job\"' && M '$B/jarvis-needs' act 'job:$jid' dismiss && [ \"\$(M '$B/jarvis-needs' count)\" = 0 ]"
mkdir -p "$H/.local/share/jarvis/answers"; echo '- 2026-12-02 10:00, asked: Approve the refund wording. Answer: Yes, the short one' > "$H/.local/share/jarvis/answers/shop.md"
aid=$(M "$B/jarvis-do" --quiet --wait --source shop "Check the refunds"); M "$B/jarvis-needs" act "job:$aid" dismiss >/dev/null 2>&1
check "an agent's next job is shown what you answered to its questions in For you; other jobs are not" "grep -q 'Answer: Yes, the short one' '$H/.local/share/jarvis/jobs/$aid/prompt.txt' && grep -q 'answered questions from this agent' '$H/.local/share/jarvis/jobs/$aid/prompt.txt' && ! grep -q 'the short one' '$H/.local/share/jarvis/jobs/$jid/prompt.txt'"
R() { env HOME="$H" JARVIS_OS_OVERRIDE=Darwin PATH="$PATHM" FAKE_STATE="$FAKE_STATE" "$B/jarvis-routine" "$@"; }
R add "chase late invoices every Monday at 9" > "$T/routine.out" 2>&1
rid=$(R list --json | jq -r '.[0].id')
check "a routine from one sentence" "grep -q 'Routine added: Chase invoices, every Monday at 09:00' '$T/routine.out' && [ -n '$rid' ]"
check "...is a timer the scheduler runs (unit files + LaunchAgent, Monday 09:00)" "[ -f '$H/.config/systemd/user/jarvis-routine-$rid.timer' ] && python3 -c \"
import plistlib; d=plistlib.load(open('$P/com.jarvis.jarvis-routine-$rid.plist','rb'))
assert d['StartCalendarInterval'] == {'Weekday': 1, 'Hour': 9, 'Minute': 0} and d['ProgramArguments'][1:] == ['run', '$rid', '--scheduled']\""
R run "$rid" > "$T/routine.run" 2>&1; sleep 1.5
check "running it starts a job with the task" "grep -q 'Started \"Chase invoices\"' '$T/routine.run' && grep -rq 'Routine \"Chase invoices\" (every Monday at 09:00): Chase late invoices' '$H/.local/share/jarvis/jobs'/*/prompt.txt"
R pause "$rid" >/dev/null
check "pause unloads it; resume brings it back" "[ ! -e '$P/com.jarvis.jarvis-routine-$rid.plist' ] && R resume '$rid' >/dev/null && [ -e '$P/com.jarvis.jarvis-routine-$rid.plist' ]"
mkdir -p "$H/Contracts"; touch "$H/Contracts/old.pdf"
R add --name "New contracts" --watch "$H/Contracts" --task "Summarise the new contract" >/dev/null
wid=$(R list --json | jq -r '.[] | select(.type=="watch") | .id')
check "a watched-folder routine watches the folder" "python3 -c \"
import plistlib; d=plistlib.load(open('$P/com.jarvis.jarvis-routine-$wid.plist','rb')); assert d['WatchPaths'] == ['$H/Contracts']\""
R run "$wid" --scheduled; n1=$(ls "$H/.local/share/jarvis/jobs" | wc -l)
touch "$H/Contracts/acme-2027.pdf"; R run "$wid" --scheduled; sleep 4.5
check "it ignores what was already there and runs for a new file, naming it" "[ \"\$(ls '$H/.local/share/jarvis/jobs' | wc -l)\" = \$(($n1 + 1)) ] && grep -rq 'acme-2027.pdf' '$H/.local/share/jarvis/jobs'/*/prompt.txt && ! grep -rq 'old.pdf' '$H/.local/share/jarvis/jobs'/*/prompt.txt"
check "a schedule that makes no sense is refused" "! R add --name Bad --calendar 'whenever' --task x && ! R add --name Fast --every 1min --task x && ! R add --name Gone --watch /no/such/folder --task x"
R rm "$rid" >/dev/null; R rm "$wid" >/dev/null
check "rm removes the routine, its units and its agent" "[ \"\$(R list --json)\" = '[]' ] && ! ls '$H/.config/systemd/user' | grep -q jarvis-routine && ! ls '$P' | grep -q jarvis-routine"

# ---------------------------------------------------------------- 7. voice path, jarvis-mac, hud
echo "7. The quick brain, jarvis-mac, HUD numbers"
: > "$FAKE_STATE/claude.log"
: > "$FAKE_STATE/hs.verbs"
out=$(M "$B/jarvis-ask" "put safari on the left half")
check "typed request → Claude's reply" "[ '$out' = 'Opened Safari.' ]"
check "on a Mac the answer shows in the island, not as one notification per step" "grep -q '^\[\"hud\",\"say\",\"Opened Safari.\"' '$FAKE_STATE/hs.verbs' && ! grep -q '^\[\"notify\"' '$FAKE_STATE/hs.verbs'"
check "the quick brain gets the Mac prompt and Mac commands (no hyprctl / omarchy)" "grep -q 'voice-command assistant on a Mac' '$FAKE_STATE/claude.log' && grep -q 'Bash(jarvis-mac:\\*)' '$FAKE_STATE/claude.log' && ! grep -q 'hyprctl' '$FAKE_STATE/claude.log' && grep -q 'jarvis-mac tile left' '$FAKE_STATE/claude.log'"
sleep 1.5   # voice-command takes one command at a time: let the spoken reply to the last one finish
: > "$FAKE_STATE/claude.log"; : > "$FAKE_STATE/hs.log"
M "$B/jarvis-ask" "next song" >/dev/null; sleep 1.5
check "an instant command needs no Claude call" "! grep -q ARGS '$FAKE_STATE/claude.log' && grep -q 'fast: jarvis-mac media next' '$H/.local/state/voice-command/log.txt'"
: > "$FAKE_STATE/hs.verbs"; M "$B/jarvis-ask" "dark mode" >/dev/null; waitfor "grep -qx '\[\"dark\",\"on\"\]' '$FAKE_STATE/hs.verbs'"; sleep 1.5
check "\"dark mode\" switches dark mode on (it used to toggle: said in dark mode, it turned the Mac light)" "grep -qx '\[\"dark\",\"on\"\]' '$FAKE_STATE/hs.verbs'"
: > "$FAKE_STATE/hs.verbs"; M "$B/jarvis-ask" "Light mode, please." >/dev/null; waitfor "grep -qx '\[\"dark\",\"off\"\]' '$FAKE_STATE/hs.verbs'"; sleep 1.5
check "...and \"light mode\" switches it off" "grep -qx '\[\"dark\",\"off\"\]' '$FAKE_STATE/hs.verbs'"
: > "$FAKE_STATE/hs.verbs"; : > "$FAKE_STATE/claude.log"; M "$B/jarvis-ask" "does this look better in dark mode" >/dev/null; sleep 1.5
check "...and a sentence that only mentions dark mode flips nothing by itself" "! grep -q '^\[\"dark\"' '$FAKE_STATE/hs.verbs' && grep -q ARGS '$FAKE_STATE/claude.log'"
: > "$FAKE_STATE/hs.verbs"; M "$B/jarvis-ask" "turn the sound off" >/dev/null; waitfor "grep -qx '\[\"volume\",\"mute\"\]' '$FAKE_STATE/hs.verbs'"; sleep 1.5
check "\"turn the sound off\" mutes the Mac (\"mute\" on its own is Jarvis's voice)" "grep -qx '\[\"volume\",\"mute\"\]' '$FAKE_STATE/hs.verbs'"
# no speech-to-text yet (its download hasn't been made): the island must say that, not "Didn't catch that."
printf 'RIFF' > "$T/nostt.wav"; : > "$FAKE_STATE/hs.verbs"
M "$B/voice-command" file "$T/nostt.wav" >/dev/null 2>&1; waitfor "grep -qx '\[\"welcome\"\]' '$FAKE_STATE/hs.verbs'"
check "without the speech model the island says so, once, and is not overwritten by \"Didn't catch that.\"" "[ \"\$(grep -c '^\[\"hud\",\"say\"' '$FAKE_STATE/hs.verbs')\" = 1 ] && grep -q 'turn speech into text' '$FAKE_STATE/hs.verbs' && ! grep -q 'catch that' '$FAKE_STATE/hs.verbs'"
check "...and the set-up window, which has the Download button, comes up" "grep -qx '\[\"welcome\"\]' '$FAKE_STATE/hs.verbs'"
mkdir -p "$H/.local/share/jarvis/whisper"; echo model > "$H/.local/share/jarvis/whisper/ggml-base.bin"; printf 'RIFF' > "$T/cmd.wav"
sleep 1; : > "$FAKE_STATE/claude.log"
M "$B/voice-command" file "$T/cmd.wav" >/dev/null 2>&1; sleep 0.5
check "speech → whisper.cpp → cleaned text → Claude" "grep -q -- '-m $H/.local/share/jarvis/whisper/ggml-base.bin -f' '$FAKE_STATE/whisper.log' && grep -q '> Open Safari\\.\$' '$H/.local/state/voice-command/log.txt'"
# the more accurate model, once downloaded, is the one used; JARVIS_STT_MODEL still picks one by name
echo model > "$H/.local/share/jarvis/whisper/ggml-large-v3-turbo-q5_0.bin"; : > "$FAKE_STATE/whisper.log"
M "$B/voice-command" file "$T/cmd.wav" >/dev/null 2>&1; sleep 0.5
check "with large-v3-turbo downloaded, whisper.cpp uses it rather than base" "grep -q -- '-m $H/.local/share/jarvis/whisper/ggml-large-v3-turbo-q5_0.bin -f' '$FAKE_STATE/whisper.log'"
: > "$FAKE_STATE/whisper.log"; M env JARVIS_STT_MODEL=base "$B/voice-command" file "$T/cmd.wav" >/dev/null 2>&1; sleep 0.5
check "...and JARVIS_STT_MODEL=base still picks the small one" "grep -q -- '-m $H/.local/share/jarvis/whisper/ggml-base.bin -f' '$FAKE_STATE/whisper.log'"
rm -f "$H/.local/share/jarvis/whisper/ggml-large-v3-turbo-q5_0.bin"
M "$KIT/bin/jarvis-kit" setup-stt --dry-run > "$T/stt-dry.log" 2>&1
check "jarvis-kit setup-stt --dry-run on a Mac: large-v3-turbo with its checksum; nothing downloaded" "grep -q 'ggml-large-v3-turbo-q5_0.bin' '$T/stt-dry.log' && [ ! -e '$H/.local/share/jarvis/whisper/ggml-large-v3-turbo-q5_0.bin' ] && grep -q 394221709cd5ad1f '$KIT/bin/jarvis-kit'"
check "jarvis-mac asks Hammerspoon and prints the answer" "[ \"\$(M '$B/jarvis-mac' ping)\" = pong ] && M '$B/jarvis-mac' active --json | jq -e '.app == \"Safari\"'"
check "jarvis-mac: an error from Hammerspoon is exit 1 with the reason" "! M '$B/jarvis-mac' explode 2>'$T/err' && grep -q 'it broke' '$T/err'"
check "jarvis-mac never hands its own input to hs (a loop that calls it keeps its lines)" "[ \"\$(printf 'a\nb\nc\n' | while read -r _l; do M '$B/jarvis-mac' ping; done | grep -c pong)\" = 3 ]"
check "jarvis-mac tells hs not to ask about launching, to print only the answer, and how long to wait" "tail -1 '$FAKE_STATE/hs.log' | grep -q '^-a -q -t 18 -c '"
check "jarvis-mac: the answer is found among anything else Hammerspoon printed" "[ \"\$(M '$B/jarvis-mac' chatty)\" = 'the answer' ]"
: > "$FAKE_STATE/misc.log"
check "jarvis-mac: when Hammerspoon is still busy, it says so and does NOT do the thing a second time itself" "! M '$B/jarvis-mac' slow launch Safari 2>'$T/busy' && grep -q 'still busy' '$T/busy' && ! M '$B/jarvis-mac' slow 2>/dev/null && ! grep -q 'open -a' '$FAKE_STATE/misc.log'"
check "jarvis-mac ready: Claude signed in, speech model there, the Mac's voice" "M '$B/jarvis-mac' ready --json | jq -e '.claude == \"ok\" and .stt == true and .voice == \"mac\"'"
: > "$FAKE_STATE/hs.verbs"; M "$B/jarvis-note" "Muted." 3
check "a short line from Jarvis goes to the island" "grep -qx '\[\"hud\",\"say\",\"Muted.\",\"3\"\]' '$FAKE_STATE/hs.verbs'"
touch "$FAKE_STATE/no-island"; : > "$FAKE_STATE/hs.verbs"; M "$B/jarvis-note" "Muted." 3
check "...and is a notification when the island is switched off" "grep -q '^\[\"notify\"' '$FAKE_STATE/hs.verbs'"
rm -f "$FAKE_STATE/no-island"
sleep 1; : > "$FAKE_STATE/hs.verbs"; M "$B/jarvis-ask" "mute" >/dev/null; sleep 1
check "saying mute shows one line in the island, not one that is replaced at once by another" "[ \"\$(grep -c '^\[\"hud\",\"say\"' '$FAKE_STATE/hs.verbs')\" = 1 ] && grep -q 'Muted. Answers show here instead.' '$FAKE_STATE/hs.verbs'"
M "$B/say-mute" off >/dev/null 2>&1
: > "$FAKE_STATE/claude.log"; M "$B/jarvis-insights" --refresh week >/dev/null 2>&1
check "the usage tips are asked for in a Mac's words: its keys and menu, no SUPER keys, bar panel or Discord" "grep -q 'assistant on their Mac' '$FAKE_STATE/claude.log' && grep -q 'Type to Jarvis in the Jarvis menu' '$FAKE_STATE/claude.log' && ! grep -q 'SUPER\|Linux desktop\|Discord\|bar panel\|hand gestures' '$FAKE_STATE/claude.log'"
# the privacy key: off, then back on with only what was on; never on for the first time
PV() { env HOME="$H" JARVIS_OS_OVERRIDE=Darwin PATH="$PATHM" FAKE_STATE="$FAKE_STATE" JARVIS_HS="$FAKE/hs" "$B/jarvis-privacy"; }
: > "$FAKE_STATE/hs.verbs"; PV
check "the privacy key with nothing listening switches nothing on (it used to start the camera)" "! SC is-active --quiet jarvis-wake && ! SC is-active --quiet jarvis-gestures && grep -q 'Nothing to switch off' '$FAKE_STATE/hs.verbs'"
SC enable --now jarvis-wake.service 2>/dev/null; : > "$FAKE_STATE/hs.verbs"; PV
check "with the wake word on: off, and it says which key brings it back" "! SC is-active --quiet jarvis-wake && [ -e '$ST/privacy' ] && grep -q 'listening are off. ⌃⌥⇧P turns them back on' '$FAKE_STATE/hs.verbs'"
: > "$FAKE_STATE/hs.verbs"; PV
check "pressed again: the wake word is back, and only that" "SC is-active --quiet jarvis-wake && ! SC is-active --quiet jarvis-gestures && [ ! -e '$ST/privacy' ] && grep -q 'On again: the wake word' '$FAKE_STATE/hs.verbs'"
# both on, the key switches both off, then you switch hand gestures off yourself: the key must not bring the camera back
env HOME="$H" JARVIS_OS_OVERRIDE=Darwin PATH="$PATHM" FAKE_STATE="$FAKE_STATE" "$B/jarvis-ctl" set gestures on; PV
env HOME="$H" JARVIS_OS_OVERRIDE=Darwin PATH="$PATHM" FAKE_STATE="$FAKE_STATE" "$B/jarvis-ctl" set gestures off
: > "$FAKE_STATE/hs.verbs"; PV
check "what you switched off yourself in the meantime stays off (the key used to switch the camera back on)" "SC is-active --quiet jarvis-wake && ! SC is-active --quiet jarvis-gestures && ! SC is-enabled --quiet jarvis-gestures.service && grep -q 'On again: the wake word' '$FAKE_STATE/hs.verbs' && ! grep -q 'hand gestures' '$FAKE_STATE/hs.verbs'"
SC disable --now jarvis-wake.service 2>/dev/null; rm -f "$ST/privacy" "$ST/privacy-was"
# terminal windows: the generated launcher, run with different login shells
for sh_ in zsh fish; do printf '#!/bin/bash\nprintf "%%s|" "$@" > "%s"\n' "$T/shell.$sh_.args" > "$T/$sh_"; chmod +x "$T/$sh_"; done
M env JARVIS_TERMINAL=terminal "$B/jarvis-term" run "Billing agent" "$H" echo "it's here"
L=$(ls -t "$ST"/term/*.command | head -1)
SHELL="$T/zsh" bash "$L" >/dev/null 2>&1; SHELL="$T/fish" bash "$L" >/dev/null 2>&1
check "a terminal window runs the command in your login shell (zsh, bash)" "[ \"\$(cat '$T/shell.zsh.args')\" = '-ilc|exec \"\$@\"|jarvis|echo|it'\"'\"'s here|' ]"
check "...and for fish, in fish's own words" "[ \"\$(cat '$T/shell.fish.args')\" = '-ilc|exec \$argv[2..-1]|jarvis|echo|it'\"'\"'s here|' ]"
check "jarvis tips opens the Mac day-one guide, and jarvis setup the set-up window" "grep -q 'FIRST-10-MINUTES-MAC.md' '$B/jarvis' && [ -f '$H/.local/share/jarvis-kit/kit/docs/FIRST-10-MINUTES-MAC.md' ] && : > '$FAKE_STATE/hs.verbs' && M '$B/jarvis' setup && grep -qx '\[\"welcome\"\]' '$FAKE_STATE/hs.verbs'"
check "jarvis-mac: without Hammerspoon, plain things still work (launch → open -a)" "env HOME='$H' PATH='$FAKE:$PATH' JARVIS_HS=/nonexistent FAKE_STATE='$FAKE_STATE' '$B/jarvis-mac' launch Safari && grep -q 'open -a Safari' '$FAKE_STATE/misc.log'"
check "...but not a picture of one window: the whole screen would be the wrong picture, so it says no" "! env HOME='$H' PATH='$FAKE:$PATH' JARVIS_HS=/nonexistent FAKE_STATE='$FAKE_STATE' '$B/jarvis-mac' screenshot '$T/w.png' window 2>/dev/null"
check "jarvis-hud info is valid JSON with the system numbers" "M '$B/jarvis-hud' info | jq -e '(.cpu|type)==\"number\" and (.mem|type)==\"number\" and (.bat|type)==\"number\" and (.agents|type)==\"number\"'"
check "jarvis-ctl status is valid JSON" "M '$B/jarvis-ctl' status | jq -e 'has(\"voice\") and has(\"wake\") and has(\"onBattery\")'"
M "$B/jarvis-theme" overlay >/dev/null
check "jarvis-theme sets the look, and says which in the menu's words" "grep -qx overlay '$H/.config/jarvis/hud-mode' && M '$B/jarvis-theme' on | grep -qx 'Rings behind the windows.' && M '$B/jarvis-theme' off | grep -qx 'Island only.' && grep -qx island '$H/.config/jarvis/hud-mode'"
check "names.md is the Mac one: the speech model is primed with words a Mac user says" "grep -q 'Jarvis, Claude, Hammerspoon' '$H/.config/jarvis/names.md' && ! grep -q 'Hyprland' '$H/.config/jarvis/names.md'"
check "what a Mac user reads or hears names no Linux command and no \"(s)\"" "! grep -n 'print(.*systemctl --user\|print(.*jarvis-ctl paused' '$B/jarvis-routine' && ! grep -q 'distraction(s)' '$B/jarvis-focus'"
# the reading window: a guide's pictures, and its links to other files of the kit
mkdir -p "$T/md/img" "$T/mdbin"; printf 'PNG' > "$T/md/img/a.png"; printf '# Guide\n' > "$T/md/guide.md"
printf '%s\n' '#!/bin/bash' "echo '<p><img src=\"img/a.png\" alt=\"a picture\" /> <a href=\"OTHER.md\">the other page</a> <a href=\"https://example.com/\">the web</a></p>'" > "$T/mdbin/cmark-gfm"
chmod +x "$T/mdbin/cmark-gfm"
M env PATH="$T/mdbin:$FAKE:$PATH" "$B/mdview" "$T/md/guide.md" >/dev/null 2>&1; pkill -f "mdview $T/md/guide.md" 2>/dev/null
page=$(ls -t "$H"/Library/Caches/jarvis-mdview/*.html 2>/dev/null | head -1)
check "a guide's pictures are put inside the page (the reading window can't reach the kit's folder)" "grep -q 'src=\"data:image/png;base64,UE5H\"' '$page' && ! grep -q 'src=\"img/' '$page'"
check "...and a link to another file of the kit becomes plain words, while a web link stays a link" "! grep -q 'OTHER.md' '$page' && grep -q 'the other page' '$page' && grep -q 'href=\"https://example.com/\"' '$page'"
# Sign In: Claude's own browser sign-in; a download that failed is not reported as an install
if ! env -i PATH=/usr/bin:/bin sh -c 'command -v claude' >/dev/null 2>&1; then   # (not on a machine with a system-wide claude)
  mkdir -p "$T/nocl" "$T/nohome"; printf '#!/bin/bash\nexit 22\n' > "$T/nocl/curl"; chmod +x "$T/nocl/curl"
  env -i HOME="$T/nohome" PATH="$T/nocl:/usr/bin:/bin" bash "$B/jarvis-claude-login" > "$T/login1.out" 2>&1 </dev/null; lrc1=$?
  check "Sign In without Claude Code: when the download fails it says so (it used to say \"installed\")" "[ $lrc1 != 0 ] && grep -q \"Couldn't download Claude Code\" '$T/login1.out' && ! grep -qi 'is installed\|was installed' '$T/login1.out'"
  printf '#!/bin/bash\necho "$*" >> "%s"\ncase "$*" in "auth status"*) echo "{\\"loggedIn\\": false}" ;; esac\nexit 0\n' "$T/cl.log" > "$T/nocl/claude"; chmod +x "$T/nocl/claude"
  env -i HOME="$T/nohome" PATH="$T/nocl:/usr/bin:/bin" bash "$B/jarvis-claude-login" > "$T/login2.out" 2>&1 </dev/null
  check "Sign In uses Claude's own browser sign-in: nothing to type" "grep -qx 'auth login' '$T/cl.log' && grep -q 'Signed in' '$T/login2.out' && ! grep -q '/login' '$T/login2.out'"
fi
check "a first install starts Hammerspoon (and so the Jarvis window) only after its last question" "awk '/Build Jarvis Chat now/{q=NR} /^    mac_start_hammerspoon\$/{s=NR} END{exit !(q && s && s>q)}' '$KIT/install.sh'"
check "install-mac.sh carries on without Claude Code: the Jarvis window has the button that installs it" "! grep -q 'install Claude Code and log in' '$KIT/install-mac.sh' && grep -q 'has an Install… button' '$KIT/install-mac.sh'"
check "jarvis-locked follows Hammerspoon's flag" "! M '$B/jarvis-locked' && touch '$ST/locked' && M '$B/jarvis-locked' && rm '$ST/locked'"
M "$B/jarvis-kit" doctor > "$T/doctor.log" 2>&1
check "doctor has a Mac section with plain fixes" "grep -q 'Hammerspoon (keys, island' '$T/doctor.log' && grep -q 'brew install --cask hammerspoon' '$T/doctor.log' && ! grep -q 'Omarchy laptop' '$T/doctor.log'"
check "doctor: the keys and background jobs can find Claude Code (it only lives in the terminal's PATH here)" "grep -q '✓.*the Jarvis keys and background jobs can find Claude Code too' '$T/doctor.log'"
if ! env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin sh -c 'command -v claude' >/dev/null 2>&1; then   # (not on a machine with a system-wide claude)
  mv "$H/.config/jarvis/mac-path" "$T/mac-path.keep"; M "$B/jarvis-kit" doctor > "$T/doctor2.log" 2>&1; mv "$T/mac-path.keep" "$H/.config/jarvis/mac-path"
  check "...and says so, with the fix, when they can't" "grep -q '! the Jarvis keys and background jobs can find Claude Code too' '$T/doctor2.log' && grep -q 'Run ./install.sh again from Terminal' '$T/doctor2.log'"
fi
check "doctor points at the set-up window, not at commands, and writes keys the Mac way" "! grep -q 'CTRL+OPTION' '$T/doctor.log' && ! grep -q 'permissions ask' '$T/doctor.log'"
check "doctor says sign in, the Mac's word, as the set-up window does" "! grep -qi 'logged in\|log in ' '$T/doctor.log' && ! sed -n '/Jarvis for Mac: Hammerspoon instead of Hyprland/,/info \"Agents\"/p' '$KIT/bin/jarvis-kit' | grep -qi 'logged in\|log in '"
check "nothing in the Mac's own files spells keys the Linux way" "! grep -rIn 'CTRL+OPTION\|Control+Option\|SUPER+' '$KIT/modules/mac'"
emoji=$(python3 - "$KIT/modules/mac/home/.local/bin" <<'PY'
import os, re, sys
bad = [f for f in sorted(os.listdir(sys.argv[1])) if os.path.isfile(os.path.join(sys.argv[1], f)) and re.search("[\U0001F300-\U0001FAFF\u2705\u274C\u2713\u2717]", open(os.path.join(sys.argv[1], f), encoding="utf-8", errors="replace").read()) and f != "jarvis-sessions"]
print(" ".join(bad))
PY
)
check "the Mac scripts put no emoji or tick marks in what they say${emoji:+: $emoji}" "[ -z '$emoji' ]"

# ---------------------------------------------------------------- 8. parity
echo "8. Every script is accounted for (modules/mac/PARITY.tsv)"
par=$(python3 - "$KIT" "$H" <<'PY'
import os, sys, fnmatch
kit, home = sys.argv[1], sys.argv[2]; bad = []
rows = {}
for line in open(f"{kit}/modules/mac/PARITY.tsv"):
    if line.startswith("#") or not line.strip(): continue
    p = line.rstrip("\n").split("\t"); rows[(p[0], p[1])] = p[2]
skip = [l.strip() for l in open(f"{kit}/modules/mac/skip") if l.strip() and not l.startswith("#")]
skipped = lambda rel: any(fnmatch.fnmatchcase(rel, s) for s in skip)
for m in ("core", "agents", "work", "self"):
    for name in sorted(os.listdir(f"{kit}/modules/{m}/home/.local/bin")):
        cls = rows.pop((m, name), None); rel = f".local/bin/{name}"
        mac = [d for d in ("home", f"home-{m}") if os.path.exists(f"{kit}/modules/mac/{d}/{rel}")]
        if cls is None: bad.append(f"{m}/{name}: not in PARITY.tsv")
        elif cls == "skipped" and not skipped(rel): bad.append(f"{name}: marked skipped but not in modules/mac/skip")
        elif cls == "ported" and not mac: bad.append(f"{name}: marked ported but there is no Mac version")
        elif cls == "shared" and (mac or skipped(rel)): bad.append(f"{name}: marked shared but it has a Mac version or is skipped")
        elif cls not in ("shared", "ported", "skipped"): bad.append(f"{name}: unknown class {cls}")
        if cls in ("shared", "ported") and m != "self" and not os.path.exists(f"{home}/{rel}"): bad.append(f"{name}: should be installed on a Mac but isn't")
bad += [f"{m}/{n}: in PARITY.tsv but not in the kit" for (m, n) in rows]
print("; ".join(bad))
PY
)
check "PARITY.tsv matches the kit, the skip list and what was installed${par:+: $par}" "[ -z '$par' ]"

# ---------------------------------------------------------------- 9. Hammerspoon Lua against a mock
echo "9. The Hammerspoon Lua (mock)"
if python3 -c 'import lupa' 2>/dev/null; then
  H2=$T/home2; mkdir -p "$H2"   # a clean install for the Lua run
  M env HOME="$H2" "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install2.log" 2>&1
  env PATH="$FAKE:$PATH" FAKE_STATE="$FAKE_STATE" python3 "$KIT/tests/mac/lua_check.py" "$H2" > "$T/lua.log" 2>&1; lrc=$?
  grep -E '^  FAIL|^SKIP|^Traceback|Error' "$T/lua.log" | head -20
  lp=$(grep -c '^  PASS' "$T/lua.log"); lf=$(grep -c '^  FAIL' "$T/lua.log")
  check "the Lua loads and behaves under a mock Hammerspoon ($lp checks)" "[ $lrc = 0 ] && [ $lf = 0 ] && [ $lp -gt 150 ]"
  # more checks, one file per area (tests/mac/lua_check_<area>.py), each on a fresh copy of the same install
  for f in "$KIT"/tests/mac/lua_check_*.py; do
    [ -e "$f" ] || continue
    area=$(basename "$f" .py); area=${area#lua_check_}
    rm -rf "$T/home-$area"; M env HOME="$T/home-$area" "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install-$area.log" 2>&1
    env PATH="$FAKE:$PATH" FAKE_STATE="$FAKE_STATE" python3 "$f" "$T/home-$area" > "$T/lua-$area.log" 2>&1; xrc=$?
    grep -E '^  FAIL|^Traceback|Error' "$T/lua-$area.log" | head -10
    xp=$(grep -c '^  PASS' "$T/lua-$area.log"); xf=$(grep -c '^  FAIL' "$T/lua-$area.log")
    check "the Lua for $area under the mock ($xp checks)" "[ $xrc = 0 ] && [ $xf = 0 ] && [ $xp -gt 0 ]"
  done
  if [ -n "${HAMMERSPOON_SRC:-}" ] && [ -d "$HAMMERSPOON_SRC/extensions" ]; then
    H3=$T/home3; mkdir -p "$H3"
    M env HOME="$H3" "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install3.log" 2>&1
    env PATH="$FAKE:$PATH" FAKE_STATE="$FAKE_STATE" python3 "$KIT/tests/mac/hs_api_check.py" "$HAMMERSPOON_SRC" "$H3" > "$T/api.log" 2>&1; arc=$?
    grep -E '^  CHECK' "$T/api.log" | head -20
    check "every Hammerspoon name and table key the Lua uses is in Hammerspoon's own documented API ($(sed -n 's/.*; \([0-9]* distinct\).*/\1/p' "$T/api.log" | head -1) names)" "[ $arc = 0 ]"
  else
    echo "  SKIP the check against Hammerspoon's own API (set HAMMERSPOON_SRC to a checkout of github.com/Hammerspoon/hammerspoon)"
  fi
else
  echo "  SKIP (pip install lupa to run the Lua against the mock)"
fi
if node -e 'require("playwright")' 2>/dev/null; then
  (cd "$KIT" && node tests/mac/pages_check.js) > "$T/pages.log" 2>&1; prc=$?
  grep -E '^  FAIL' "$T/pages.log" | head -20
  pp=$(grep -c '^  PASS' "$T/pages.log")
  check "the tray and the set-up window work in a real browser engine ($pp checks: buttons, keyboard, light and dark)" "[ $prc = 0 ] && [ $pp -gt 10 ]"
else
  echo "  SKIP the pages in a browser (needs Node with Playwright)"
fi

# ---------------------------------------------------------------- 10. update keeps the launcher line; uninstall
echo "10. take, uninstall"
echo "# my edit" >> "$B/jarvis-eod"
M "$B/jarvis-kit" take jarvis-eod >/dev/null 2>&1
check "jarvis-kit take restores the kit's file, still through the Mac launcher" "[ \"\$(head -1 '$B/jarvis-eod')\" = '#!/bin/bash $MS/jrun' ] && ! grep -q 'my edit' '$B/jarvis-eod'"
M "$B/jarvis-kit" take say >/dev/null 2>&1
check "take picks the Mac version of a ported script" "grep -q '/usr/bin/say' '$B/say'"
echo 'hs.alert.show("added after Jarvis")' >> "$H/.hammerspoon/init.lua"
cp "$KIT/bin/jarvis-kit" "$T/jarvis-kit-copy" 2>/dev/null
M "$H/.local/share/jarvis-kit/kit/bin/jarvis-kit" uninstall --yes > "$T/uninstall.log" 2>&1; rc=$?
check "uninstall exits 0" "[ $rc = 0 ]"
check "Jarvis's line is gone from init.lua; yours (old and new) stay" "! grep -q 'require, \"jarvis\"' '$H/.hammerspoon/init.lua' && grep -q 'my own Hammerspoon config' '$H/.hammerspoon/init.lua' && grep -q 'added after Jarvis' '$H/.hammerspoon/init.lua'"
check "Jarvis's hooks are gone from settings.json; your settings are as they were" "[ \"\$(jq -S . '$H/.claude/settings.json')\" = \"\$(jq -S . '$T/settings.json.orig')\" ]"
check "kit files are gone, your data stays" "[ ! -e '$B/jarvis-mac' ] && [ ! -e '$H/.hammerspoon/jarvis/init.lua' ] && [ ! -e '$MS/jrun' ] && [ ! -e '$H/.config/jarvis/mac-path' ] && [ -f '$H/.local/share/jarvis/tasks.json' ] && [ -f '$H/.config/jarvis/kit.env' -o ! -e '$H/.config/jarvis/kit.env' ]"
check "uninstall would never make hs ask to launch Hammerspoon (-a; the reload itself is skipped in a test HOME)" "grep -q '\"\$hs\" -a -t 5 -c' '$KIT/bin/jarvis-kit'"

# ---------------------------------------------------------------- 11. Linux is untouched
echo "11. Linux installs don't change"
HL=$T/linux; mkdir -p "$HL"
env HOME="$HL" "$KIT/install.sh" --yes --no-systemd --no-plugins --no-setup-voice --modules core --name Sam > "$T/linux.log" 2>&1; rc=$?
check "a Linux core install still works" "[ $rc = 0 ] && [ -x '$HL/.local/bin/say' ]"
check "...with nothing from the mac module" "[ ! -e '$HL/.hammerspoon' ] && [ ! -e '$HL/.local/share/jarvis/mac' ] && [ ! -e '$HL/.local/bin/jarvis-mac' ] && [ ! -e '$HL/.local/bin/jarvis-needs' ] && ! grep -q JARVIS_OS '$HL/.config/jarvis/kit.env'"
check "...scripts keep their own first line and are byte-identical to the kit" "cmp -s '$HL/.local/bin/jarvis-do' '$KIT/modules/core/home/.local/bin/jarvis-do' && cmp -s '$HL/.local/bin/say' '$KIT/modules/core/home/.local/bin/say'"
check "...the lock check is hyprlock's" "grep -q 'pgrep -x hyprlock' '$HL/.local/bin/jarvis-locked'"
: > "$FAKE_STATE/claude.log"; env HOME="$HL" PATH="$FAKE:$PATH" "$HL/.local/bin/jarvis-insights" --refresh week >/dev/null 2>&1
check "...and the usage tips are asked for in the same Linux words as before" "grep -q 'assistant on their Linux desktop' '$FAKE_STATE/claude.log' && grep -q 'push-to-talk SUPER+ALT+V), typing (SUPER+ALT+J or the bar panel), instant' '$FAKE_STATE/claude.log' && grep -q 'Discord replies and \"what did X say?\", tasks, morning brief and end-of-day wrap,' '$FAKE_STATE/claude.log' && grep -qx 'hand gestures (camera).' '$FAKE_STATE/claude.log'"
check "the mac module can't be picked on Linux" "! env HOME='$T/linux2' '$KIT/install.sh' --yes --dry-run --modules core,mac > '$T/linux2.log' 2>&1 && grep -q \"can't be installed on Linux\" '$T/linux2.log'"
check "on a Mac the desktop and server modules are refused" "! M env HOME='$T/mac3' '$KIT/install.sh' --yes --dry-run --modules core,desktop > '$T/mac3.log' 2>&1 && grep -q \"isn't for a Mac\" '$T/mac3.log'"

# ---------------------------------------------------------------- 12. more checks, one file per area
# tests/mac/checks_<area>.sh: sourced here, with everything above available (check, M, SC, B, H, ST, T, FAKE_STATE ...)
for f in "$KIT"/tests/mac/checks_*.sh; do
  [ -e "$f" ] || continue
  echo "12. $(basename "$f" .sh | sed 's/^checks_//')"
  # shellcheck disable=SC1090
  . "$f"
done

echo
echo "RESULT: $pass passed, $fail failed"
[ "$fail" = 0 ]
