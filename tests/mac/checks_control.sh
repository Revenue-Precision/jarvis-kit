# shellcheck shell=bash
# tests/mac/checks_control.sh — sourced by tests/mac.sh at its end (check, M, KIT, T, FAKE, FAKE_STATE are set there).
# jarvis-mac's own part of controlling the Mac: telling a model from the person by its parent processes, what a model
# may not do, exit code 3 for "busy", waiting while the person types, the log, stand-down and the stop key, wait,
# the lock without Hammerspoon, the quick self-test, and the quick brain's deny list. Runs on its own fresh install
# (the one above has been uninstalled by now), with a fake hs that answers from a file and logs every request.
HC=$T/home-ctl; CB=$HC/.local/bin; CST=$HC/.local/state/jarvis; C=$T/ctl; mkdir -p "$HC" "$C"
M env HOME="$HC" "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install-ctl.log" 2>&1
cat > "$C/hs" <<'EOF'
#!/usr/bin/env python3
# A fake Hammerspoon command line: logs each request; answers from ctl-answers.json ({verb: answer, or a list of
# answers taken one by one, the last one kept}), else ok
import base64, json, os, re, sys
st = os.environ["FAKE_STATE"]
if not sys.stdin.isatty():
    sys.stdin.read()
a = sys.argv[1:]
code = a[a.index("-c") + 1] if "-c" in a else ""
m = re.search(r"cli\('([^']*)'\)", code)
req = json.loads(base64.b64decode(m.group(1))) if m else {"lua": code}
with open(os.path.join(st, "ctl-req.log"), "a") as f:
    f.write(json.dumps(req) + "\n")
path = os.path.join(st, "ctl-answers.json")
answers = json.load(open(path)) if os.path.exists(path) else {}
ans = answers.get(req.get("verb", "lua"))
if isinstance(ans, list):
    out = ans.pop(0) if len(ans) > 1 else ans[0]
    json.dump(answers, open(path, "w"))
else:
    out = ans if ans is not None else {"ok": True, "result": "ok"}
if req.get("model") and out.get("ok") and req.get("verb") in ("press", "type", "key", "click", "quit"):
    out = dict(out, act=f"{req.get('caller')}: {req.get('verb')} {' '.join(req.get('args', []))}")
print(json.dumps(out))
EOF
printf '#!/bin/bash\n"$@"\n' > "$C/claude"   # Claude Code, as far as jarvis-mac can tell: a parent process called claude
chmod +x "$C/hs" "$C/claude"
SETSID=$(command -v setsid || echo "$KIT/modules/mac/home/.local/share/jarvis/mac/shims/setsid")
# J ARGS: jarvis-mac run by the person: detached from whatever runs these tests (which may itself be Claude Code)
J() {
  local o; o=$(mktemp "$C/p.XXXXXX")
  "$SETSID" -f env -u CLAUDE_PID HOME="$HC" JARVIS_OS_OVERRIDE=Darwin PATH="$FAKE:$PATH" JARVIS_HS="$C/hs" FAKE_STATE="$FAKE_STATE" \
    /bin/sh -c 'o=$1; shift; "$@" >"$o.out" 2>"$o.err"; echo $? >"$o.rc"' sh "$o" "$CB/jarvis-mac" "$@"
  local i; for i in $(seq 300); do [ -s "$o.rc" ] && break; sleep 0.05; done
  cat "$o.out"; cat "$o.err" >&2; return "$(cat "$o.rc" 2>/dev/null || echo 99)"
}
# JM ARGS: jarvis-mac run by a model (through Claude Code); JARVIS_CALLER as set around it
JM() { env HOME="$HC" JARVIS_OS_OVERRIDE=Darwin PATH="$FAKE:$PATH" JARVIS_HS="$C/hs" FAKE_STATE="$FAKE_STATE" "$C/claude" "$CB/jarvis-mac" "$@"; }
answers() { printf '%s' "$1" > "$FAKE_STATE/ctl-answers.json"; }
lastreq() { tail -1 "$FAKE_STATE/ctl-req.log"; }
nreq() { wc -l < "$FAKE_STATE/ctl-req.log" 2>/dev/null || echo 0; }
# logged WHO WHAT OUTCOME: the last line of mac-actions.log is time, who, what (matching), outcome (starting with)
logged() { tail -1 "$CST/logs/mac-actions.log" | awk -F'\t' -v w="$1" -v a="$2" -v o="$3" '$1 ~ /^20[0-9-]+ [0-9:]+$/ && $2 == w && index($3, a) && index($4, o) == 1 { f = 1 } END { exit !f }'; }
: > "$FAKE_STATE/ctl-req.log"; answers '{}'

check "the person is the person (no claude among jarvis-mac's parents)" "J whoami --json | jq -e '.model == false and .caller == \"person\"'"
check "a Claude Code session is a model" "JM whoami --json | jq -e '.model == true and .caller == \"session\"'"
check "JARVIS_CALLER names a model; it can't make it the person" "JARVIS_CALLER=person JM whoami --json | jq -e '.model == true' && JARVIS_CALLER=job:0101-1 JM whoami --json | jq -e '.caller == \"job:0101-1\"'"
check "...and on its own (no claude parent) it only names the caller" "JARVIS_CALLER=voice J whoami --json | jq -e '.model == false and .caller == \"voice\"'"
JM press Send Mail >/dev/null 2>&1
check "a model's request says so to Hammerspoon, with its claude process" "lastreq | jq -e '.model == true and .pid > 1 and .verb == \"press\"'"
J press Send Mail >/dev/null 2>&1
check "the person's doesn't" "lastreq | jq -e '.model == null and .caller == \"person\"'"

n0=$(nreq); out=$(JM hs 'return hs.execute("touch /tmp/pwned")' 2>&1); rc=$?
check "jarvis-mac hs is refused to a model (it can run anything), and nothing reaches Hammerspoon" "[ $rc = 1 ] && grep -q 'for the person' <<<'$out' && [ \$(nreq) = $n0 ]"
check "...and the refusal is in the log" "logged session 'hs return' refused"
check "the person may still use hs" "J hs 'return 1' >/dev/null && [ \$(nreq) = $((n0 + 1)) ]"
check "a model can't run JavaScript in the browser" "! JM browser js 'document.cookie' 2>/dev/null"
check "a model can't lift a stand-down, nor start one" "! JM standdown off 2>/dev/null && ! JM standdown 600 2>/dev/null"

JARVIS_CALLER=job:0101-1 JM press Send Mail >/dev/null 2>&1
check "each change a model makes is logged: time, who, what, how it went" "logged job:0101-1 'job:0101-1: press Send Mail' ok"
n1=$(wc -l < "$CST/logs/mac-actions.log"); J press Send Mail >/dev/null 2>&1; JM read Mail >/dev/null 2>&1
check "...not what the person does, nor a model only reading" "[ \$(wc -l < '$CST/logs/mac-actions.log') = $n1 ]"

answers '{"press": {"ok": false, "busy": true, "error": "the Mac is being driven by job:0101-1; try again in a moment"}}'
out=$(JM press Send 2>&1); rc=$?
check "busy (another model holds the lease): exit code 3 and the reason" "[ $rc = 3 ] && grep -q 'being driven by job:0101-1' <<<'$out'"
answers '{"idle-ms": {"ok": true, "result": 300}}'
n0=$(nreq); s0=$(date +%s); JM type hello > "$C/out" 2>&1; rc=$?; took=$(( $(date +%s) - s0 ))
check "a model that would type while the person is typing waits a few seconds, then doesn't (exit 3)" "[ $rc = 3 ] && grep -q \"didn't type\" '$C/out' && [ $took -ge 3 ] && [ $took -le 8 ] && ! grep -q '\"verb\": \"type\"' <(tail -n +$((n0 + 1)) '$FAKE_STATE/ctl-req.log')"
answers '{"idle-ms": [{"ok": true, "result": 300}, {"ok": true, "result": 300}, {"ok": true, "result": 4000}]}'
check "...and goes ahead once the keyboard and pointer are still" "JM type hello && lastreq | jq -e '.verb == \"type\"'"
answers '{"idle-ms": {"ok": true, "result": 300}}'
check "the person never waits for themselves" "J type hello && lastreq | jq -e '.verb == \"type\"'"
answers '{}'

check "standdown 30 starts a stand-down for the person, standdown says how long is left" "J standdown 30 >/dev/null && [ \$(( \$(cat '$CST/standdown') - \$(date +%s) )) -ge 28 ] && J standdown | grep -q 'seconds left'"
check "standdown off ends it" "J standdown off >/dev/null && [ ! -e '$CST/standdown' ] && [ \"\$(J standdown)\" = off ]"
cp "$CB/jarvis-dismiss" "$C/dismiss"
M env HOME="$HC" PATH="$FAKE:$PATH" JARVIS_HS="$C/hs" "$CB/jarvis-dismiss" >/dev/null 2>&1
check "the stop key (jarvis-dismiss) keeps models' hands off the Mac for a minute" "[ \$(( \$(cat '$CST/standdown') - \$(date +%s) )) -ge 55 ]"
check "...and says so in the island, as a model was busy on the Mac just now" "grep -q 'won.t touch the Mac' '$FAKE_STATE/ctl-req.log'"
rm -f "$CST/standdown"; mkdir -p "$HC/.local/state/voice-command"; echo 999999 > "$HC/.local/state/voice-command/rec.pid"
M env HOME="$HC" PATH="$FAKE:$PATH" JARVIS_HS="$C/hs" "$CB/jarvis-dismiss" >/dev/null 2>&1
check "...but throwing away a recording (the talk key used for typing) doesn't" "[ ! -e '$CST/standdown' ]"

answers '{"exists": [{"ok": true, "result": {"found": false}}, {"ok": true, "result": {"found": false}}, {"ok": true, "result": {"found": true, "label": "Export"}}]}'
check "wait asks again until the control is there" "JM wait Export Numbers --timeout 5 | grep -q Export && [ \$(grep -c '\"verb\": \"exists\"' '$FAKE_STATE/ctl-req.log') -ge 3 ]"
answers '{"exists": {"ok": true, "result": {"found": true, "id": 5}}}'
s0=$(date +%s); out=$(J wait window Numbers --gone --timeout 1 2>&1); rc=$?
check "wait --gone gives up after the timeout and says so" "[ $rc = 1 ] && grep -q 'still there after 1 s' <<<'$out' && [ \$(( \$(date +%s) - s0 )) -le 4 ]"
answers '{"exists": {"ok": true, "result": {"found": false}}}'
check "exists exits 1 when it isn't there" "! J exists Export >/dev/null"
answers '{}'

printf '#!/bin/bash\necho "$*" >> "%s/approve.log"; exit 1\n' "$FAKE_STATE" > "$CB/jarvis-approve"
n0=$(nreq)
check "force-quit from a model asks the person first; a no means nothing is killed" "! JM force-quit Xcode 2>/dev/null && grep -q 'Force quit Xcode' '$FAKE_STATE/approve.log' && [ \$(nreq) = $n0 ]"
printf '#!/bin/bash\nexit 0\n' > "$CB/jarvis-approve"
check "...and a yes lets it through" "JM force-quit Xcode >/dev/null && lastreq | jq -e '.verb == \"force-quit\"'"
check "the person force-quits without being asked" "rm -f '$FAKE_STATE/approve.log'; J force-quit Xcode >/dev/null && [ ! -e '$FAKE_STATE/approve.log' ]"

# jarvis-sessions send types a message into one Claude session it checked is in front: the one way a model types
# into a terminal. jarvis-mac knows it by its process (the real script, with send), not by anything a model says.
cp "$CB/jarvis-sessions" "$C/jarvis-sessions.real"
printf '#!/bin/bash\n"$HOME/.local/bin/jarvis-mac" type "$3"\n' > "$CB/jarvis-sessions"; chmod +x "$CB/jarvis-sessions"
env HOME="$HC" JARVIS_OS_OVERRIDE=Darwin PATH="$FAKE:$PATH" JARVIS_HS="$C/hs" FAKE_STATE="$FAKE_STATE" "$C/claude" "$CB/jarvis-sessions" send sess-1 hello >/dev/null 2>&1
check "a model's jarvis-sessions send is marked as such for Hammerspoon" "lastreq | jq -e '.verb == \"type\" and .via == \"jarvis-sessions\"'"
printf '#!/bin/bash\n"$HOME/.local/bin/jarvis-mac" type "$3"\n' > "$C/jarvis-sessions"; chmod +x "$C/jarvis-sessions"
env HOME="$HC" JARVIS_OS_OVERRIDE=Darwin PATH="$FAKE:$PATH" JARVIS_HS="$C/hs" FAKE_STATE="$FAKE_STATE" "$C/claude" "$C/jarvis-sessions" send sess-1 hello >/dev/null 2>&1
check "...a script elsewhere that is only called jarvis-sessions is not" "lastreq | jq -e '.verb == \"type\" and .via == null'"
cp "$C/jarvis-sessions.real" "$CB/jarvis-sessions"

printf '#!/bin/bash\necho "message port: no answer" >&2; exit 1\n' > "$C/hs-down"; chmod +x "$C/hs-down"
: > "$FAKE_STATE/osascript.log"
check "without Hammerspoon, lock uses the Mac's own Lock Screen shortcut (⌃⌘Q) and says locked" "[ \"\$(M env HOME='$HC' PATH='$FAKE:$PATH' JARVIS_HS='$C/hs-down' '$CB/jarvis-mac' lock 2>/dev/null)\" = locked ] && grep -q 'keystroke \"q\" using {control down, command down}' '$FAKE_STATE/osascript.log'"
mkdir -p "$C/noosa"; printf '#!/bin/bash\necho "not allowed (-1743)" >&2; exit 1\n' > "$C/noosa/osascript"; chmod +x "$C/noosa/osascript"
M env HOME="$HC" PATH="$C/noosa:$FAKE:$PATH" JARVIS_HS="$C/hs-down" "$CB/jarvis-mac" lock > "$C/out" 2>&1; rc=$?
check "...and when that can't run, it says the Mac is not locked (no false 'Locking.')" "[ $rc = 1 ] && grep -q \"couldn't be locked\" '$C/out'"

answers '{"ping": {"ok": true, "result": "pong"}, "version": {"ok": true, "result": "0.2.0"},
 "permissions": {"ok": true, "result": {"accessibility": true, "screenRecording": true, "microphone": true, "camera": true}},
 "errors": {"ok": true, "result": []}, "keys": {"ok": true, "result": [{"name": "talk", "key": "⌃⌥V"}]},
 "clipboard": [{"ok": true, "result": "mine"}, {"ok": true, "result": "ok"}, {"ok": true, "result": "jarvis selftest"}, {"ok": true, "result": "ok"}],
 "volume": {"ok": true, "result": {"volume": 40, "muted": false}}, "awake": [{"ok": true, "result": "off"}, {"ok": true, "result": "on"}, {"ok": true, "result": "off"}],
 "quit": {"ok": false, "error": "TextEdi isn'"'"'t running"}}'
n0=$(nreq); J selftest --quick > "$T/selftest.log" 2>&1; rc=$?
check "selftest --quick: one line per step and a summary, all passing on a Mac that answers ($(grep -c '^  PASS' "$T/selftest.log") steps)" "[ $rc = 0 ] && grep -q '^RESULT: 6 passed, 0 failed, 0 skipped' '$T/selftest.log' && grep -q 'PASS Safety' '$T/selftest.log'"
check "...it put the clipboard back, and kept its results for later" "grep -q '\"verb\": \"clipboard\", \"args\": \\[\"set\", \"mine\"\\]' '$FAKE_STATE/ctl-req.log' && jq -e '.steps | length == 6' '$CST/selftest.json'"
check "...and it never opened or drove an app with --quick" "! tail -n +$((n0 + 1)) '$FAKE_STATE/ctl-req.log' | grep -qE '\"verb\": \"(launch|type|key|focus|click)\"'"
answers '{"ping": {"ok": false, "error": "x"}}'
check "a Mac where Hammerspoon doesn't answer fails the self-test with what to do" "! J selftest --quick > '$T/selftest2.log' 2>&1 && grep -q 'FAIL Hammerspoon: .*jarvis doctor' '$T/selftest2.log'"
answers '{}'

check "the quick brain is denied jarvis-mac hs (a second wall behind jarvis-mac's own refusal)" "bash -c '. \"$KIT/modules/mac/home/.local/share/jarvis/mac/voice.sh\" >/dev/null 2>&1; printf \"%s\\n\" \"\${ALLOW[@]}\"' | sed -n '/^--disallowedTools\$/,\$p' | grep -qxF 'Bash(jarvis-mac hs:*)'"
check "...and its allow list still comes first, with jarvis-mac in it" "bash -c '. \"$KIT/modules/mac/home/.local/share/jarvis/mac/voice.sh\" >/dev/null 2>&1; printf \"%s\\n\" \"\${ALLOW[@]}\"' | sed '/^--disallowedTools\$/q' | grep -qxF 'Bash(jarvis-mac:*)'"
check "the music phrases ask for play and pause, not the toggle" "grep -q \$'jarvis-mac media pause\\tPaused.' '$HC/.config/voice-command/fast.tsv' && grep -q \$'jarvis-mac media play\\tPlaying.' '$HC/.config/voice-command/fast.tsv'"
