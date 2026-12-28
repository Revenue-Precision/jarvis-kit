# tests/mac/checks_orchestration.sh — sourced by tests/mac.sh at its end (check, waitfor, M, B, H, ST, T, FAKE,
# FAKE_STATE, CLP and hook() come from there). Approvals that outlive the Bash timeout, sending to a session safely,
# session states, stopping / reaping / retrying jobs, agent runs on a copy of an open session, and answering a Claude
# Code permission from the Needs-you list.
# its own fresh install: by the time this runs, tests/mac.sh has uninstalled its own (section 10)
OLD_H=$H OLD_B=$B OLD_MS=$MS OLD_ST=$ST
H=$T/home-orch; B=$H/.local/bin; MS=$H/.local/share/jarvis/mac; ST=$H/.local/state/jarvis
rm -rf "$H"; mkdir -p "$H"
M env JARVIS_TERMINAL_PATH="$MS/shims:$FAKE:/usr/bin" "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install-orch.log" 2>&1
check "a fresh pretend-Mac install for these checks" "[ -x '$B/jarvis-permission-hook' ] && [ -x '$B/jarvis-needs' ]"
OJ=$H/.local/share/jarvis/jobs
# a slow job for stop and pause: the fake Claude sleeps when the task says SLOWJOB, and records its environment
cp "$FAKE/claude" "$T/claude.orig"
cat > "$FAKE/claude" <<EOF
#!/bin/bash
echo "ENV BASH_MAX_TIMEOUT_MS=\${BASH_MAX_TIMEOUT_MS:-}" >> "\$FAKE_STATE/claude.log"
case "\$*" in *"agents --json"*) [ -e "\$FAKE_STATE/native.json" ] && { cat "\$FAKE_STATE/native.json"; exit 0; } ;; esac
case "\$*" in *"This is a retry"*) ;; *SLOWJOB*) echo "ARGS \$*" >> "\$FAKE_STATE/claude.log"; exec sleep 120 ;; esac
exec "$T/claude.orig" "\$@"
EOF
chmod +x "$FAKE/claude"

# ---------------------------------------------------------------- approvals a job can wait out
: > "$FAKE_STATE/claude.log"
jid=$(M "$B/jarvis-do" --quiet --wait "Find a desk")
check "a job's Bash may wait long enough for an approval (BASH_MAX_TIMEOUT_MS), and it is told to pass the timeout and ask again on exit 4" "grep -qx 'ENV BASH_MAX_TIMEOUT_MS=660000' '$FAKE_STATE/claude.log' && grep -q 'timeout set to 600000' '$OJ/$jid/prompt.txt' && grep -q 'Exit 4 means it is still waiting' '$OJ/$jid/prompt.txt'"
check "a job on a Mac may never run Lua inside Hammerspoon (jarvis-mac hs is refused)" "grep -q -- '--disallowedTools Bash(jarvis-mac hs:\*)' '$FAKE_STATE/claude.log'"
check "the job records its Claude session and its process id" "jq -e '(.session | length) == 36 and (.pid > 0)' '$OJ/$jid/job.json' && grep -q -- \"--session-id \$(jq -r .session '$OJ/$jid/job.json')\" '$FAKE_STATE/claude.log'"
M env JARVIS_CALLER=job:test JARVIS_APPROVE_SLICE=1 "$B/jarvis-approve" "Send the invoice to Acme?" > "$T/ap1.out" 2>&1; ap1=$?
apf=$(ls "$ST/needs"/approve-*.json 2>/dev/null | head -1)
exp1=$(jq -r .expires "$apf" 2>/dev/null)
check "jarvis-approve returns after its slice with exit 4 (still waiting), and the question stays in the list" "[ $ap1 = 4 ] && grep -q 'Run the same command again' '$T/ap1.out' && M '$B/jarvis-needs' list --json | jq -e '[.items[] | select(.kind==\"approval\" and .title==\"Send the invoice to Acme?\")] | length == 1'"
M env JARVIS_CALLER=job:test JARVIS_APPROVE_SLICE=1 "$B/jarvis-approve" "Send the invoice to Acme?" >/dev/null 2>&1; ap2=$?
check "asking again keeps the same item and its first time limit (4 hours from the first ask)" "[ $ap2 = 4 ] && [ \"\$(ls '$ST/needs'/approve-*.json | wc -l)\" = 1 ] && [ \"\$(jq -r .expires '$apf')\" = '$exp1' ] && [ \$(( $exp1 - \$(date +%s) )) -gt 14000 ]"
M "$B/jarvis-needs" act "need:$(basename "$apf" .json)" approve
check "an answered question leaves the list at once, even while nobody is waiting on it" "M '$B/jarvis-needs' list --json | jq -e '[.items[] | select(.kind==\"approval\")] | length == 0' && [ -f '$apf' ]"
apr=${apf%.json}.result; jq '.hold = 1' "$apf" > "$apf.t" && mv "$apf.t" "$apf"; M "$B/jarvis-needs" list --json >/dev/null
check "...and the answer is kept for whoever asked, even after the hour a cut-off question stays" "[ -f '$apf' ] && [ \"\$(cat '$apr')\" = approve ]"
M env JARVIS_CALLER=job:test JARVIS_APPROVE_SLICE=1 "$B/jarvis-approve" "Send the invoice to Acme?" > "$T/ap3.out" 2>&1; ap3=$?
check "an answer given between two asks is picked up by the next one" "[ $ap3 = 0 ] && grep -qx approved '$T/ap3.out' && [ -z \"\$(ls '$ST/needs'/approve-*.json 2>/dev/null)\" ]"

# ---------------------------------------------------------------- session states
hook SessionStart '{"session_title":"Billing agent"}' sess-o; hook UserPromptSubmit '{"prompt":"fix it"}' sess-o; hook Stop '{}' sess-o
hook Notification '{"notification_type":"agent_completed","message":"Background agent finished"}' sess-o
check "an agent_completed notification after the turn ended is not 'needs you'" "[ \"\$(jq -r .state '$ST/sessions/sess-o.json')\" = done ]"
hook Notification '{"notification_type":"auth_success","message":"Signed in"}' sess-o
check "...nor is a sign-in" "[ \"\$(jq -r .state '$ST/sessions/sess-o.json')\" = done ]"
hook Notification '{"notification_type":"permission_prompt","message":"Claude needs your permission to use Bash"}' sess-o
check "a permission_prompt notification is" "[ \"\$(jq -r .state '$ST/sessions/sess-o.json')\" = needs-you ]"
hook UserPromptSubmit '{"prompt":"go on"}' sess-o
hook PermissionRequest '{"tool_name":"Bash","tool_input":{"command":"npm test"}}' sess-o
hook PostToolUse '{"tool_name":"Bash","tool_input":{"command":"npm test"}}' sess-o
check "answering a permission in the terminal takes it off 'needs you' as soon as the tool has run (PostToolUse)" "jq -e '.state == \"working\" and .asks == []' '$ST/sessions/sess-o.json'"
check "the hooks cover PostToolUse and PostToolUseFailure, and the permission hook is registered" "jq -e '([.hooks.PostToolUse[], .hooks.PostToolUseFailure[]] | map(.hooks[0].command) | all(test(\"jarvis-session-hook\"))) and ([.hooks.PermissionRequest[].hooks[0] | select(.command | test(\"jarvis-permission-hook\"))][0].timeout == 600)' '$H/.claude/settings.json'"
printf '{"hooks":{"PreToolUse":[{"matcher":"*","hooks":[{"type":"command","command":"\\"$HOME/.local/bin/jarvis-session-hook\\"","timeout":5}]}]}}\n' > "$T/old-settings.json"
M env CLAUDE_SETTINGS="$T/old-settings.json" python3 "$MS/claude-hooks.py" install
check "an older install gets the missing hooks from install(), without doubling what it had" "jq -e '(.hooks.PreToolUse | length) == 1 and (.hooks.PostToolUse | length) == 1 and (.hooks.PermissionRequest | length) == 2' '$T/old-settings.json' && M env CLAUDE_SETTINGS='$T/old-settings.json' python3 '$MS/claude-hooks.py' status"
( sleep 3000 >/dev/null 2>&1 & echo $! > "$T/claude-standin2.pid" ); CLP2=$(cat "$T/claude-standin2.pid")
jq -cn '{session_id:"sess-h", hook_event_name:"SessionStart", cwd:"/tmp/acme-site"}' | M env CLAUDE_CODE_ENTRYPOINT=sdk-cli CLAUDE_PID="$CLP2" "$B/jarvis-session-hook"
jq -cn '{session_id:"sess-h", hook_event_name:"UserPromptSubmit", cwd:"/tmp/acme-site", prompt:"hello"}' | M env CLAUDE_PID="$CLP" "$B/jarvis-session-hook"
check "an agent's headless run doesn't hide the same session opened by hand (the marker is the run's own process)" "[ \"\$(jq -r .state '$ST/sessions/sess-h.json')\" = working ] && [ ! -e '$ST/sessions/.headless-sess-h' ]"
jq -cn '{session_id:"sess-h2", hook_event_name:"SessionStart", cwd:"/tmp"}' | M env CLAUDE_CODE_ENTRYPOINT=sdk-cli CLAUDE_PID="$CLP2" "$B/jarvis-session-hook"
kill "$CLP2" 2>/dev/null
waitfor "M '$B/jarvis-sessions' --json >/dev/null; [ ! -e '$ST/sessions/.headless-sess-h2' ]"
check "a headless run's marker goes with its process" "[ ! -e '$ST/sessions/.headless-sess-h2' ]"

# ---------------------------------------------------------------- sending to a session
hook PermissionRequest '{"tool_name":"Bash","tool_input":{"command":"rm -rf build"}}' sess-o
: > "$FAKE_STATE/hs.verbs"
M "$B/jarvis-sessions" send sess-o "also update the README" > "$T/send1.out" 2>&1; s1=$?
check "send refuses while the session waits on a permission (Return would answer it), and types nothing" "[ $s1 = 2 ] && grep -q 'waiting on a question or a permission' '$T/send1.out' && ! grep -q '\"type\"' '$FAKE_STATE/hs.verbs'"
hook PostToolUse '{"tool_name":"Bash","tool_input":{"command":"rm -rf build"}}' sess-o
M "$B/jarvis-sessions" send sess-o "also update the README" > "$T/send2.out" 2>&1; s2=$?
check "with no tab to reach and no window of its own in front, the message goes on the clipboard, not typed anywhere" "[ $s2 = 1 ] && grep -q 'on the clipboard' '$T/send2.out' && ! grep -q '\"type\"' '$FAKE_STATE/hs.verbs' && grep -q '\"clipboard\",\"set\"' '$FAKE_STATE/hs.verbs'"
jq '.tty = "ttys009"' "$ST/sessions/sess-o.json" > "$T/so.json" && mv "$T/so.json" "$ST/sessions/sess-o.json"
mkdir -p "$T/termfake"
printf '#!/bin/bash\n[ "$2" = Terminal ] && exit 0; exit 1\n' > "$T/termfake/pgrep"
printf '#!/bin/bash\necho "$*" >> "$FAKE_STATE/osascript.log"; case "$*" in *"do script"*/dev/ttys009*) echo ok ;; esac\n' > "$T/termfake/osascript"
chmod +x "$T/termfake"/*
: > "$FAKE_STATE/hs.verbs"
M env PATH="$T/termfake:$FAKE:$PATH" "$B/jarvis-sessions" send sess-o "also update the README" > "$T/send3.out" 2>&1; s3=$?
check "Terminal: the message goes straight to the session's tab by its tty, without focusing it or typing" "[ $s3 = 0 ] && grep -q 'Sent to Billing agent' '$T/send3.out' && tail -1 '$FAKE_STATE/osascript.log' | grep -q 'do script (item 1 of argv) in t' && ! tail -1 '$FAKE_STATE/osascript.log' | grep -q activate && ! grep -qE '\"(type|focus|key)\"' '$FAKE_STATE/hs.verbs'"
echo "$(uuidgen 2>/dev/null || echo sess-main)" > "$T/sid"; cp "$T/sid" "$H/.config/jarvis/session-id"
msid=$(cat "$T/sid"); hook SessionStart '{"session_title":"Jarvis"}' "$msid"; hook PermissionRequest '{"tool_name":"Bash","tool_input":{"command":"ls"}}' "$msid"
: > "$FAKE_STATE/hs.verbs"
M "$B/jarvis-session" send "book the dentist" > "$T/js.out" 2>&1
check "the quick box's hand-off to the main session never presses Return while it waits on a question" "grep -q 'waiting on a question' '$T/js.out' && ! grep -q 'Sent to' '$T/js.out' && ! grep -qE '\"(type|key)\"' '$FAKE_STATE/hs.verbs'"
hook SessionEnd '{}' "$msid"; hook SessionEnd '{}' sess-o; rm -f "$H/.config/jarvis/session-id"

# ---------------------------------------------------------------- stopping, reaping, retrying jobs
mkdir -p "$T/repo" && git -C "$T/repo" init -q -b main && echo one > "$T/repo/a.txt" && git -C "$T/repo" add a.txt && git -C "$T/repo" -c user.name=Sam -c user.email=sam@example.com commit -qm one
echo "my own edit" > "$T/repo/a.txt"
sj=$(M "$B/jarvis-do" --quiet --cwd "$T/repo" "SLOWJOB tidy the readme")
waitfor "grep -q 'SLOWJOB tidy' '$FAKE_STATE/claude.log' && pgrep -f 'sleep 120' >/dev/null"
check "a running job is listed as running, with its process id" "jq -e '.status == \"running\" and .pid > 0' '$OJ/$sj/job.json' && [ \"\$(git -C '$T/repo' branch --show-current)\" = 'jarvis/$sj' ]"
M "$B/jarvis-jobs" log "$sj" > "$T/log.out" 2>&1
check "jarvis-jobs log says what it is and how it stands" "grep -q 'SLOWJOB tidy the readme' '$T/log.out' && grep -q 'Status: running' '$T/log.out'"
M "$B/jarvis-jobs" stop "$sj" > "$T/stop.out" 2>&1
check "jarvis-jobs stop: the job is stopped and marked so, its Claude is gone" "jq -e '.status == \"stopped\" and .spoken == \"Stopped by hand.\"' '$OJ/$sj/job.json' && grep -q 'Stopped:' '$T/stop.out' && ! pgrep -f 'sleep 120' >/dev/null"
check "...and the repository is back on its branch with your own edit" "[ \"\$(git -C '$T/repo' branch --show-current)\" = main ] && grep -qx 'my own edit' '$T/repo/a.txt'"
check "a stopped job is on the Needs-you list with Try Again" "M '$B/jarvis-needs' list --json | jq -e '.items[] | select(.id == \"job:$sj\") | .kind == \"failed\" and .status == \"stopped\" and (.actions | map(.label) | index(\"Try Again\"))'"
M "$B/jarvis-jobs" retry "$sj" > "$T/retry.out" 2>&1; rj=$(tail -1 "$T/retry.out")
waitfor "jq -e '.status != \"running\"' '$OJ/$rj/job.json'"
check "Try Again starts a new job with the same folder, told not to redo what the first try did" "[ '$rj' != '$sj' ] && jq -e '.source == \"retry:$sj\" and .cwd == \"$T/repo\" and (.opts | index(\"--cwd\"))' '$OJ/$rj/job.json' && grep -q 'This is a retry' '$OJ/$rj/prompt.txt' && grep -q 'do not repeat anything' '$OJ/$rj/prompt.txt'"
M "$B/jarvis-needs" act "job:$sj" dismiss; M "$B/jarvis-needs" act "job:$rj" dismiss
mkdir -p "$OJ/0101-000000-1"; jq -n '{id:"0101-000000-1", task:"A job from before a restart", status:"running", started:"2026-01-01T00:00:00Z", pid:999999}' > "$OJ/0101-000000-1/job.json"
M "$B/jarvis-jobs" say > "$T/say.out"
check "a 'running' job whose process has gone is reaped: lost, not running for ever" "jq -e '.status == \"lost\" and .finished != null and .spoken == \"This job stopped before it finished.\"' '$OJ/0101-000000-1/job.json' && grep -q '^0 running' '$T/say.out'"
pj=$(M "$B/jarvis-do" --quiet "SLOWJOB research desks")
waitfor "grep -q 'SLOWJOB research' '$FAKE_STATE/claude.log' && pgrep -f 'sleep 120' >/dev/null"
M "$B/jarvis-ctl" pause --stop "testing" >/dev/null 2>&1
check "Pause with --stop also stops jarvis-do jobs" "jq -e '.status == \"stopped\"' '$OJ/$pj/job.json' && ! pgrep -f 'sleep 120' >/dev/null"
sk=$(M "$B/jarvis-do" --quiet --wait "Find a chair")
check "a job refused because Jarvis is paused is 'skipped', not 'failed', and says how to go on" "jq -e '.status == \"skipped\" and (.spoken | test(\"paused\"))' '$OJ/$sk/job.json'"
M "$B/jarvis-ctl" resume >/dev/null 2>&1
for j in 0101-000000-1 "$pj" "$sk"; do M "$B/jarvis-needs" act "job:$j" dismiss; done

# ---------------------------------------------------------------- an agent run while you have its session open
mkdir -p "$T/agrepo" && git -C "$T/agrepo" init -q -b main && git -C "$T/agrepo" -c user.name=Sam -c user.email=sam@example.com commit -q --allow-empty -m one
cp "$H/.config/jarvis/agents.json" "$T/agents.json.orig" 2>/dev/null
jq -n --arg r "$T/agrepo" '{demo: {title: "Demo", repo: $r, product: "Demo", session: "sess-agent"}}' > "$H/.config/jarvis/agents.json"
hook SessionStart '{"session_title":"Demo"}' sess-agent
: > "$FAKE_STATE/claude.log"
M env JARVIS_WEEKEND=1 "$B/jarvis-agent" run demo "Fix the footer" --now > "$T/agent.out" 2>&1
aj=$(ls -1t "$OJ" | grep -- '-demo$' | head -1)
check "an agent run while its session is open works on a copy (--fork-session) and says so" "grep -q -- '--resume sess-agent --fork-session --session-id' '$FAKE_STATE/claude.log' && grep -q 'working on a copy of its session' '$T/agent.out' && jq -e '.forked == true and .session != \"sess-agent\" and .agent == \"demo\" and .brief == \"Fix the footer\" and .pid > 0' '$OJ/$aj/job.json'"
check "...and on a Mac the agent may ask you mid-run with jarvis-approve" "grep -q 'Bash(jarvis-approve:\*)' '$FAKE_STATE/claude.log' && grep -q 'jarvis-approve' \"\$(ls -1t '$H/.local/share/jarvis/agents/demo/runs/'*.prompt.txt | head -1)\""
oj=$(M "$B/jarvis-agent" open demo --json)
check "jarvis-agent open --json says what Jarvis Chat opens as a chat, and that its terminal is open right now" "echo '$oj' | jq -e --arg r '$T/agrepo' '.mode == \"session\" and .key == \"agent:demo\" and .title == \"Demo agent\" and .cwd == \$r and .sessionId == \"sess-agent\" and .live == true' >/dev/null"
hook SessionEnd '{}' sess-agent
# a product agent opens as a chat in Jarvis Chat, when the app here can open agents; else in a terminal as before
mkdir -p "$H/Applications/Jarvis Chat.app/Contents/MacOS"; printf '#!/bin/sh\n# knows --agent-chat\n' > "$H/Applications/Jarvis Chat.app/Contents/MacOS/jarvis-chat"
: > "$FAKE_STATE/misc.log"; M env JARVIS_AGENTS_OPEN= "$B/jarvis-agent" open demo >/dev/null 2>&1
check "jarvis-agent open hands the agent to Jarvis Chat (--agent-chat session:<name>): no terminal" "grep -q 'open -n -a .*Jarvis Chat.app --args --agent-chat session:demo' '$FAKE_STATE/misc.log' && ! grep -q 'open -a Terminal' '$FAKE_STATE/misc.log'"
: > "$FAKE_STATE/misc.log"; M env JARVIS_AGENTS_OPEN= "$B/jarvis-agent" open demo --terminal >/dev/null 2>&1; M env JARVIS_AGENTS_OPEN=terminal "$B/jarvis-agent" open demo >/dev/null 2>&1
check "...--terminal, or JARVIS_AGENTS_OPEN=terminal, resumes it in a terminal" "[ \"\$(grep -c 'open -a Terminal' '$FAKE_STATE/misc.log')\" = 2 ] && ! grep -q 'agent-chat' '$FAKE_STATE/misc.log'"
rm -rf "$H/Applications/Jarvis Chat.app"
[ -f "$T/agents.json.orig" ] && cp "$T/agents.json.orig" "$H/.config/jarvis/agents.json" || rm -f "$H/.config/jarvis/agents.json"
M "$B/jarvis-needs" act "job:$aj" dismiss >/dev/null 2>&1

# ---------------------------------------------------------------- Claude Code's own list of sessions
echo '[{"sessionId":"nat-1","name":"Docs rewrite","cwd":"/tmp/docs","status":"busy","kind":"background"},{"sessionId":"nat-2","cwd":"/tmp/site","status":"compacting","kind":"interactive"}]' > "$FAKE_STATE/native.json"
rm -f "$ST/native-sessions.json"
jq -n --argjson t "$(( $(date +%s) - 4000 ))" '{id:"sess-stale", cwd:"/tmp/old", state:"working", pid:0, ts:$t}' > "$ST/sessions/sess-stale.json"
M "$B/jarvis-sessions" --json > "$T/native.out"
check "sessions Claude Code knows but the hooks don't show too: a background session that is busy is working" "jq -e '.[] | select(.id==\"nat-1\") | .live and .state == \"working\" and .kind == \"background\" and .title == \"Docs rewrite\"' '$T/native.out'"
check "...a status Jarvis doesn't know shows as idle, never as needs you" "jq -e '.[] | select(.id==\"nat-2\") | .state == \"idle\" and .title == \"site\"' '$T/native.out' && ! M '$B/jarvis-needs' list --json | jq -e '.items[] | select(.title | test(\"site|Docs rewrite\"))'"
check "...and a hook record with no process that Claude Code doesn't know either is dropped" "! jq -e '.[] | select(.id==\"sess-stale\")' '$T/native.out'"
M "$B/jarvis-sessions" send nat-1 "hello" > "$T/native-send.out" 2>&1; ns=$?
check "send doesn't type at a background session" "[ $ns = 1 ] && grep -q 'background session' '$T/native-send.out'"
rm -f "$FAKE_STATE/native.json" "$ST/native-sessions.json" "$ST/sessions/sess-stale.json"

# ---------------------------------------------------------------- answering a permission from the Needs-you list
phook() {   # phook NAME EVENT_JSON [env...]: run the permission hook in the background; its output goes to $T/perm.NAME
  local n=$1 ev=$2; shift 2
  ( echo "$ev" | M env CLAUDE_PID="$CLP" JARVIS_PERMISSION_WAIT=20 "$@" "$B/jarvis-permission-hook" > "$T/perm.$n" 2>&1; echo "rc=$?" >> "$T/perm.$n" ) &
}
pev() { jq -cn --arg c "$1" '{session_id:"sess-p", hook_event_name:"PermissionRequest", cwd:"/tmp/acme-site", tool_name:"Bash", tool_input:{command:$c, description:"Run the tests"}}'; }
hook SessionStart '{"session_title":"Billing agent"}' sess-p; hook UserPromptSubmit '{"prompt":"test it"}' sess-p
hook PermissionRequest "$(pev 'npm test' | jq -c '{tool_name, tool_input}')" sess-p
phook a "$(pev 'npm test')"
waitfor "M '$B/jarvis-needs' list --json | jq -e '.items[] | select(.kind==\"permission\")'"
pid1=$(M "$B/jarvis-needs" list --json | jq -r '.items[] | select(.kind=="permission") | .id')
check "a permission request is on the Needs-you list: who asks, exactly what will run, Allow Once / Deny / Open Session" "M '$B/jarvis-needs' list --json | jq -e '.items[0] | .kind == \"permission\" and .title == \"Billing agent wants to use Bash\" and .detail == \"npm test\" and .source == \"acme-site\" and (.actions | map(.label) == [\"Allow Once\",\"Deny\",\"Open Session\"])'"
check "...instead of a second 'Billing agent needs you' row for the same session" "[ \"\$(M '$B/jarvis-needs' list --json | jq '[.items[] | select(.kind==\"session\")] | length')\" = 0 ]"
check "the voice sentence names it" "M '$B/jarvis-needs' say | grep -q 'Billing agent wants to use Bash'"
mkdir -p "$T/cw"; printf '#!/bin/bash\n"$@"\n' > "$T/cw/claude"; chmod +x "$T/cw/claude"   # a process called claude above it
M "$T/cw/claude" "$B/jarvis-needs" act "$pid1" allow > "$T/model-allow.out" 2>&1; ma=$?
check "a Claude session can't press Allow (only the person, or the voice when exactly one is waiting)" "[ $ma = 1 ] && grep -q 'Only the person can allow' '$T/model-allow.out' && M '$B/jarvis-needs' list --json | jq -e '.items[] | select(.id == \"$pid1\")'"
# the person's Allow: from the tray (Hammerspoon has no Claude Code above it). When these tests themselves run inside a
# Claude Code session, every command they start is a model caller, so the click is what the tray's act writes
if python3 -c 'import os, subprocess, sys
p = os.getpid()
while p > 1:
    o = subprocess.run(["ps", "-o", "ppid=", "-o", "args=", "-p", str(p)], capture_output=True, text=True).stdout.split()
    if not o: break
    if any(os.path.basename(w) == "claude" for w in o[1:3]): sys.exit(0)
    p = int(o[0])
sys.exit(1)'; then echo allow > "$ST/permissions/${pid1#permission:}.answer"
else M "$B/jarvis-needs" act "$pid1" allow; fi
waitfor "grep -q rc= '$T/perm.a'"
check "Allow Once: the hook tells Claude Code to allow this once" "head -1 '$T/perm.a' | jq -e ' .hookSpecificOutput.hookEventName == \"PermissionRequest\" and .hookSpecificOutput.decision == {behavior:\"allow\"}' && grep -qx rc=0 '$T/perm.a' && [ -z \"\$(ls '$ST/permissions'/*.json 2>/dev/null)\" ]"
hook PostToolUse "$(pev 'npm test' | jq -c '{tool_name, tool_input}')" sess-p
hook PermissionRequest "$(pev 'rm -rf dist' | jq -c '{tool_name, tool_input}')" sess-p
phook b "$(pev 'rm -rf dist')"
waitfor "M '$B/jarvis-needs' list --json | jq -e '.items[] | select(.kind==\"permission\")'"
M "$B/jarvis-needs" act-one permission deny > "$T/actone.out" 2>&1
waitfor "grep -q rc= '$T/perm.b'"
check "Deny (here by voice, the only request waiting): Claude is told no, with your name" "grep -q '^Denied: Billing agent wants to use Bash: rm -rf dist' '$T/actone.out' && head -1 '$T/perm.b' | jq -e ' .hookSpecificOutput.decision == {behavior:\"deny\", message:\"Sam said no from the Needs You list.\"}'"
hook PermissionRequest "$(pev 'make' | jq -c '{tool_name, tool_input}')" sess-p; hook PermissionRequest "$(pev 'make install' | jq -c '{tool_name, tool_input}')" sess-p
phook c "$(pev 'make')"; phook d "$(pev 'make install')"
waitfor "[ \"\$(M '$B/jarvis-needs' list --json | jq '[.items[] | select(.kind==\"permission\")] | length')\" = 2 ]"
M "$B/jarvis-needs" act-one permission allow > "$T/actone2.out" 2>&1; a2=$?
check "the voice can't answer when more than one request is waiting" "[ $a2 = 1 ] && grep -q '2 permission requests are waiting' '$T/actone2.out'"
hook PostToolUse "$(pev 'make' | jq -c '{tool_name, tool_input}')" sess-p
waitfor "grep -q rc= '$T/perm.c'"
check "answered in the terminal (the tool ran): the hook stops by itself, says nothing, and the item goes" "grep -qx rc=0 '$T/perm.c' && ! grep -q hookSpecificOutput '$T/perm.c' && [ \"\$(M '$B/jarvis-needs' list --json | jq '[.items[] | select(.kind==\"permission\")] | length')\" = 1 ]"
hook Stop '{}' sess-p
waitfor "grep -q rc= '$T/perm.d'"
check "...and when the turn ends, every request still open is settled too" "grep -qx rc=0 '$T/perm.d' && ! grep -q hookSpecificOutput '$T/perm.d'"
echo "$(pev 'ls')" | M env CLAUDE_CODE_ENTRYPOINT=sdk-cli "$B/jarvis-permission-hook" > "$T/perm.e"; pe=$?
check "background jobs (claude -p) are left alone by default: no wait, no answer" "[ $pe = 0 ] && [ ! -s '$T/perm.e' ] && [ -z \"\$(ls '$ST/permissions'/*.json 2>/dev/null)\" ]"
M "$B/jarvis-ctl" set tray-permissions off
echo "$(pev 'ls')" | M "$B/jarvis-permission-hook" > "$T/perm.f"
check "jarvis-ctl set tray-permissions off (JARVIS_TRAY_PERMISSIONS=off in kit.env) turns it off for sessions" "grep -qx 'JARVIS_TRAY_PERMISSIONS=\"off\"' '$H/.config/jarvis/kit.env' && [ ! -s '$T/perm.f' ] && [ -z \"\$(ls '$ST/permissions'/*.json 2>/dev/null)\" ]"
M "$B/jarvis-ctl" set tray-permissions on
check "the permission hook never prints or fails on rubbish" "out=\$(echo 'not json' | M '$B/jarvis-permission-hook'; echo rc=\$?) && [ \"\$out\" = rc=0 ]"
hook SessionEnd '{}' sess-p
cp "$T/claude.orig" "$FAKE/claude"
H=$OLD_H B=$OLD_B MS=$OLD_MS ST=$OLD_ST
