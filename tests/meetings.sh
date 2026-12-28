# shellcheck shell=bash
# tests/meetings.sh — sourced by tests/run.sh (uses its check, $KIT, $T). Runs `jarvis-meetings refresh` in a throwaway
# HOME with a stand-in for jarvis-claude that prints a canned answer (no Claude, no calendar).
HMT=$T/home-meetings; MT=$KIT/modules/work/home/.local/bin/jarvis-meetings; MTEV=$HMT/.local/state/jarvis/events.json
mkdir -p "$HMT/.local/bin" "$HMT/.config/jarvis"
printf '#!/bin/sh\ncat "$HOME/answer"\n' > "$HMT/.local/bin/jarvis-claude"; chmod +x "$HMT/.local/bin/jarvis-claude"
mt() { printf '%s\n' "$@" > "$HMT/answer"; HOME=$HMT bash "$MT" refresh >/dev/null 2>"$T/meetings.err"; }   # mt LINE... → its exit code
mt_titles() { jq -r 'map(.title) | join(",")' "$MTEV" 2>/dev/null; }
E1='{"start":"2026-01-05T09:00:00+00:00","end":"2026-01-05T09:15:00+00:00","title":"Stand-up [team]","link":""}'
E2='{"start":"2026-01-05T11:00:00+00:00","end":"2026-01-05T12:00:00+00:00","title":"Review","link":""}'
BOTH='Stand-up [team],Review'
mt "[$E1,$E2]"; rc=$?
check "meetings: a bare list on one line" "[ $rc = 0 ] && [ \"\$(mt_titles)\" = '$BOTH' ] && [ \"\$(jq '.[0].s' '$MTEV')\" = 1767603600 ]"
rm -f "$MTEV"; mt '```json' "[$E1,$E2]" '```'; rc=$?
check "meetings: a list on one line in a code block" "[ $rc = 0 ] && [ \"\$(mt_titles)\" = '$BOTH' ]"
rm -f "$MTEV"; mt 'Here are [2] events:' '```json' '[' "  $E1," "  $E2" ']' '```' 'Anything else?'; rc=$?
check "meetings: a list over several lines with sentences around it" "[ $rc = 0 ] && [ \"\$(mt_titles)\" = '$BOTH' ]"
mt "[$E1,{\"title\":\"Cut off\",\"attendees\":[],"; rc=$?
check "meetings: a list that was cut off fails and leaves the last good calendar" "[ $rc = 1 ] && [ \"\$(mt_titles)\" = '$BOTH' ]"
mt 'I could not find a calendar tool.'; rc=$?
check "meetings: an answer without a list fails and says why" "[ $rc = 1 ] && grep -q 'not a list of events' '$T/meetings.err' && [ \"\$(mt_titles)\" = '$BOTH' ]"
mt '```json' '[]' '```'; rc=$?
check "meetings: an empty day clears the calendar" "[ $rc = 0 ] && [ \"\$(jq length '$MTEV')\" = 0 ]"
