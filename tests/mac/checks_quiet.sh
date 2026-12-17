# shellcheck shell=bash
# Sourced by tests/mac.sh (section 12): quiet mode for notifications (JARVIS_NOTIFY_MODE="quiet", jarvis-ctl set quiet on).
# Only what needs the person interrupts them: an agent's "done" is kept with the agent, what is shown is grouped by
# who sent it, and a finished scheduled job isn't on the Needs you list. Off unless switched on: without it everything
# is shown as before.
HQ=$T/home-quiet; QB=$T/quiet-bin; QL=$T/quiet-sent.log
mkdir -p "$HQ/.local/bin" "$HQ/.config/jarvis" "$HQ/.config/say" "$HQ/.local/state/jarvis" "$HQ/.local/share/jarvis/jobs" "$QB"
for s in jarvis-notify jarvis-brief jarvis-log jarvis-ctl; do cp "$KIT/modules/core/home/.local/bin/$s" "$HQ/.local/bin/"; done
cp "$KIT/modules/mac/home/.local/bin/jarvis-needs" "$HQ/.local/bin/"; chmod +x "$HQ/.local/bin/"*
touch "$HQ/.config/say/muted"
printf '#!/bin/sh\necho "SENT $*" >> "%s"\n' "$QL" > "$QB/notify-send"
printf '#!/bin/sh\nwhile [ $# -gt 0 ]; do case "$1" in --setenv=*) export "${1#--setenv=}"; shift ;; -*) shift ;; *) break ;; esac; done\nexec "$@"\n' > "$QB/systemd-run"
chmod +x "$QB/notify-send" "$QB/systemd-run"
QN() { env -u JARVIS_NOTIFY_DRYRUN HOME="$HQ" PATH="$QB:$PATHM" JARVIS_NOTIFIER=desktop "$HQ/.local/bin/jarvis-notify" "$@"; }
QNEEDS() { env HOME="$HQ" PATH="$QB:$PATHM" "$HQ/.local/bin/jarvis-needs" list --json; }
qjob() {   # qjob ID SOURCE STATUS: a finished background job
  mkdir -p "$HQ/.local/share/jarvis/jobs/$1"
  printf '{"id":"%s","task":"Task %s","source":"%s","status":"%s","spoken":"Said %s"}\n' "$1" "$1" "$2" "$3" "$1" > "$HQ/.local/share/jarvis/jobs/$1/job.json"
}
: > "$QL"; echo 'JARVIS_USER_NAME="Sam"' > "$HQ/.config/jarvis/kit.env"
QNEEDS >/dev/null 2>&1; sleep 1   # the list only shows what finished after it was first opened
qjob 1201-100000-1 planner done; qjob 1201-100000-2 manual done; qjob 1201-100000-3 planner failed
QN --title "Planner" --level ok --source do:planner "Booked a block"
QNEEDS > "$T/quiet-needs-all.json" 2>/dev/null
check "quiet mode is off unless switched on: an agent's 'done' is shown, and every finished job is on the Needs you list" "grep -q 'SENT .*Booked a block' '$QL' && [ \"\$(jq '[.items[] | select(.kind == \"job\" or .kind == \"failed\")] | length' '$T/quiet-needs-all.json')\" = 3 ]"
env HOME="$HQ" JARVIS_OS_OVERRIDE=Darwin PATH="$PATHM" FAKE_STATE="$FAKE_STATE" "$HQ/.local/bin/jarvis-ctl" set quiet on
check "jarvis-ctl set quiet on writes the setting, and status shows it" "grep -qx 'JARVIS_NOTIFY_MODE=\"quiet\"' '$HQ/.config/jarvis/kit.env' && [ \"\$(env HOME='$HQ' JARVIS_OS_OVERRIDE=Darwin PATH=\"\$PATHM\" FAKE_STATE='$FAKE_STATE' '$HQ/.local/bin/jarvis-ctl' status | jq -r .quiet)\" = true ]"
: > "$QL"
QN --title "Planner" --level ok --source do:planner "Booked another block"
QN --title "Marketing" --level info --source marketing "Post scheduled"
QN --recent 5 > "$T/quiet-recent.log" 2>&1
check "quiet: an agent's or a scheduled job's 'done' is not shown" "[ ! -s '$QL' ]"
check "...it is kept, and jarvis-notify --recent lists it" "grep -q '(quiet) ok \\[do:planner\\] Planner: Booked another block' '$T/quiet-recent.log' && grep -q '(quiet) info \\[marketing\\]' '$T/quiet-recent.log'"
QN --title "Your job" --level ok --source do:voice "The thing you asked for is done"
QN --title "Meeting" "Starts in five minutes"
QN --title "Marketing" --level error --source marketing "LinkedIn refused the post"
check "...work you started yourself, a message with no source, and a failure are still shown" "grep -q 'SENT .*The thing you asked for is done' '$QL' && grep -q 'SENT .*Starts in five minutes' '$QL' && grep -q 'SENT .*LinkedIn refused the post' '$QL'"
: > "$QL"
QN --title "Grants" --level warn --source grants "The call closes in 16 days"
QN --title "Grants" --level warn --source grants "The scope is still waiting on you"
QN --title "Costs" --level warn --source costs "Slack payment is failing"
g1=$(sed -n 1p "$QL" | sed -nE 's/.* -r ([0-9]+) .*/\1/p'); g2=$(awk '/2 updates/{print; exit}' "$QL" | sed -nE 's/.* -r ([0-9]+) .*/\1/p'); g3=$(grep 'Slack payment' "$QL" | sed -nE 's/.* -r ([0-9]+) .*/\1/p')
check "quiet: a second message from the same agent takes the place of the first and lists both" "[ -n '$g1' ] && [ '$g1' = '$g2' ] && grep -q 'The call closes in 16 days' <(sed -n '/2 updates/,\$p' '$QL') && grep -q 'The scope is still waiting on you' '$QL'"
check "...another agent's message stays its own" "[ -n '$g3' ] && [ '$g3' != '$g1' ] && ! grep 'Slack payment' '$QL' | grep -q updates"
: > "$QL"
env -u JARVIS_NOTIFY_DRYRUN HOME="$HQ" PATH="$QB:$PATHM" JARVIS_NOTIFIER=desktop JARVIS_NOTIFY_GROUP_MIN=0 "$HQ/.local/bin/jarvis-notify" --title "Grants" --level warn --source grants "A day later"
check "...and only while the first is recent (JARVIS_NOTIFY_GROUP_MIN)" "grep -q 'A day later' '$QL' && ! grep -q updates '$QL'"
QN --title "Outbound" --level decision --source outbound "Send the batch of 30?"
QN --title "Outbound" --level decision --source outbound "And the follow-ups?"
QNEEDS > "$T/quiet-needs.json" 2>/dev/null
check "two decisions from one agent are one item on the Needs you list, with both" "[ \"\$(jq '[.items[] | select(.kind == \"decision\")] | length' '$T/quiet-needs.json')\" = 1 ] && jq -r '.items[] | select(.kind == \"decision\") | .detail' '$T/quiet-needs.json' | grep -q 'Send the batch of 30' && jq -r '.items[] | select(.kind == \"decision\") | .detail' '$T/quiet-needs.json' | grep -q 'And the follow-ups'"
check "quiet: a scheduled job that finished is not on the Needs you list; one you started and one that failed are" "[ \"\$(jq -r '[.items[] | select(.kind == \"job\" or .kind == \"failed\") | .id] | sort | join(\" \")' '$T/quiet-needs.json')\" = 'job:1201-100000-2 job:1201-100000-3' ]"
env HOME="$HQ" JARVIS_OS_OVERRIDE=Darwin PATH="$PATHM" FAKE_STATE="$FAKE_STATE" "$HQ/.local/bin/jarvis-ctl" set quiet off
: > "$QL"; QN --title "Planner" --level ok --source do:planner "Shown again"
check "jarvis-ctl set quiet off: everything is shown as before" "grep -q 'SENT .*Shown again' '$QL' && ! grep -q ' -r ' '$QL'"
check "the 'N agent runs going' note is left out in quiet mode" "grep -q 'QUIET_NOTES' '$KIT/modules/work/home/.local/bin/jarvis-watch'"
