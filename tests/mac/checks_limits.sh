# shellcheck shell=bash
# Sourced by tests/mac.sh (section 12): jarvis-limits, Claude's 5-hour and weekly limits as Claude Code reports them to
# its status line. Off until switched on; switching it on keeps the status line the person had, and off puts
# ~/.claude/settings.json back as it was.
HL=$T/home-limits; mkdir -p "$HL/.claude" "$HL/.local/bin" "$HL/.config/jarvis"
cp "$KIT/modules/core/home/.local/bin/jarvis-limits" "$HL/.local/bin/"; chmod +x "$HL/.local/bin/jarvis-limits"
LM() { env HOME="$HL" "$HL/.local/bin/jarvis-limits" "$@"; }
soon=$(( $(date +%s) + 3600 ))
lim_in() { printf '{"model":{"id":"m","display_name":"Opus"},"rate_limits":{"five_hour":{"used_percentage":23.5,"resets_at":%s},"seven_day":{"used_percentage":41.2,"resets_at":%s}}}' "$1" "$soon"; }
check "limits: off at first, and status says so without numbers" "[ \"\$(LM status | jq -c '[.on,.five_hour,.seven_day]')\" = '[false,null,null]' ]"
printf '{\n  "model": "opus",\n  "statusLine": {"type": "command", "command": "cat > %s/mine.in; echo MINE"}\n}\n' "$HL" > "$HL/.claude/settings.json"
cp "$HL/.claude/settings.json" "$T/limits-settings.orig"
LM on > "$T/limits-on.log" 2>&1
check "limits on: Claude Code's status line becomes Jarvis's, the rest of the settings stay, a copy is kept" "[ \"\$(jq -r .statusLine.command '$HL/.claude/settings.json')\" = '~/.local/bin/jarvis-limits statusline' ] && [ \"\$(jq -r .model '$HL/.claude/settings.json')\" = opus ] && ls '$HL'/.claude/settings.json.bak.* && [ \"\$(LM status | jq -r .on)\" = true ]"
lim_in "$soon" > "$T/limits.in"; LM statusline < "$T/limits.in" > "$T/limits.out" 2>&1
check "...the status line you had still runs, with the same input, and prints its own line" "[ \"\$(cat '$T/limits.out')\" = MINE ] && cmp -s '$T/limits.in' '$HL/mine.in'"
check "...and the two limits are kept" "[ \"\$(LM status | jq -c '[.five_hour.used, .seven_day.used, .five_hour.resets, .model]')\" = '[0.235,0.412,$soon,\"Opus\"]' ]"
check "...jarvis-limits say gives one sentence" "LM say | grep -q '23 percent of the 5-hour limit and 41 percent of the weekly limit'"
printf '{"model":{"display_name":"Opus"}}' | LM statusline >/dev/null 2>&1
check "...a reply without limits leaves the numbers already kept" "[ \"\$(LM status | jq -r .seven_day.used)\" = 0.412 ]"
lim_in 1000 | LM statusline >/dev/null 2>&1
check "...a window whose reset time has passed is left out" "[ \"\$(LM status | jq -c '[.five_hour, .seven_day.used]')\" = '[null,0.412]' ]"
LM on > "$T/limits-on2.log" 2>&1
check "...switching on twice keeps the first status line remembered" "grep -q 'Already on' '$T/limits-on2.log' && jq -r .command '$HL/.config/jarvis/statusline-before.json' | grep -q MINE"
LM off >/dev/null 2>&1
check "limits off: settings.json says what it said before and nothing is kept" "[ \"\$(jq -cS . '$HL/.claude/settings.json')\" = \"\$(jq -cS . '$T/limits-settings.orig')\" ] && [ ! -e '$HL/.local/state/jarvis/claude-limits.json' ] && [ ! -e '$HL/.config/jarvis/statusline-before.json' ]"
echo '{}' > "$HL/.claude/settings.json"; LM on >/dev/null 2>&1
check "with no status line of your own, Jarvis prints the model and the two limits" "[ \"\$(lim_in $soon | LM statusline)\" = 'Opus · 5h 23% · week 41%' ]"
LM off >/dev/null 2>&1
check "...and off takes the status line away again" "[ \"\$(jq -c . '$HL/.claude/settings.json')\" = '{}' ]"
echo 'not json' > "$HL/.claude/settings.json"
check "settings that aren't valid JSON are left alone" "! LM on && [ \"\$(cat '$HL/.claude/settings.json')\" = 'not json' ]"
check "jarvis-ctl status carries the limits, and 'set limits' is the switch" "grep -q 'claudeLimits' '$KIT/modules/core/home/.local/bin/jarvis-ctl' && grep -q 'limits)' '$KIT/modules/core/home/.local/bin/jarvis-ctl'"
