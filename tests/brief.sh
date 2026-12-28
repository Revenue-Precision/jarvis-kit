# shellcheck shell=bash
# tests/brief.sh — sourced by tests/run.sh (uses its ok/bad/check, $KIT, $T). Builds the morning brief's prompt with
# `morning-brief --print-prompt` in a throwaway HOME (no Claude, nothing sent) and checks the brief.d add-ons.
echo "== morning-brief add-ons (brief.d): scripts and notes become sections; a failing or slow one never breaks the brief"
HB=$T/home-brief; MB=$KIT/modules/core/home/.local/bin/morning-brief
mkdir -p "$HB/.config/jarvis" "$HB/.local/bin" "$HB/.local/share/brief" "$HB/Work" "$HB/.local/state/brief"
printf 'JARVIS_USER_NAME="Sam"\nJARVIS_MODULES="core"\nJARVIS_WORK_DIR="%s/Work"\nJARVIS_BRIEF_D_TIMEOUT="2"\n' "$HB" > "$HB/.config/jarvis/kit.env"
cp "$KIT/modules/core/home/.local/share/brief/prompt.txt" "$HB/.local/share/brief/prompt.txt"
printf '#!/bin/sh\necho "- [abcd1234] water the plants"\n' > "$HB/.local/bin/jtask"; chmod +x "$HB/.local/bin/jtask"
bp() { HOME=$HB PATH="$HB/.local/bin:$PATH" timeout 60 bash "$MB" --print-prompt 2>/dev/null; }
out=$(bp); rc=$?
check "--print-prompt prints the prompt without Claude (no add-ons: the section says none)" "[ $rc = 0 ] && grep -q 'water the plants' <<<\"\$out\" && grep -A1 '^3c2\\. Add-ons' <<<\"\$out\" | grep -qx none && ! grep -q '^### ' <<<\"\$out\""
D=$HB/.config/jarvis/brief.d; mkdir -p "$D"
printf 'Say the garden line in one short sentence.\n' > "$D/10-garden.md"
printf '#!/bin/sh\necho "Tomatoes: 3 ripe"\n' > "$D/10-garden.sh"; chmod +x "$D/10-garden.sh"
printf 'echo "half a section"; exit 3\n' > "$D/20-broken.sh"
printf 'sleep 10; echo "too late"\n' > "$D/30-slow.sh"
printf 'true\n' > "$D/40-quiet.sh"
printf 'echo "R&D __TASKS__ dry=$JARVIS_BRIEF_DRY"\n' > "$D/50-amp.sh"
: > "$HB/.local/state/brief/last.log"
out=$(bp); rc=$?
check "add-ons: a note and its script land in the prompt, note first, under a heading" "[ $rc = 0 ] && grep -q '^### garden (10-garden.md)' <<<\"\$out\" && grep -q '^Tomatoes: 3 ripe' <<<\"\$out\" && [ \"\$(grep -n 'garden (10-garden.md)' <<<\"\$out\" | cut -d: -f1)\" -lt \"\$(grep -n 'garden (10-garden.sh)' <<<\"\$out\" | cut -d: -f1)\" ]"
check "add-ons: a failing, a hung and a silent script are left out, and the log says which" "! grep -q 'half a section\\|too late\\|40-quiet' <<<\"\$out\" && grep -q 'brief.d: 20-broken.sh left out (exit 3)' '$HB/.local/state/brief/last.log' && grep -q 'brief.d: 30-slow.sh left out (exit 124)' '$HB/.local/state/brief/last.log'"
check "add-ons: their text is kept as it is (an & and a placeholder name), and scripts are told it's a dry run" "grep -q '^R&D __TASKS__ dry=1\$' <<<\"\$out\" && ! grep -q '__EXTRA__' <<<\"\$out\""
printf 'You are a brief. Tasks: __TASKS__\n' > "$HB/.local/share/brief/prompt.txt"
out=$(bp)
check "add-ons: a prompt of your own without the placeholder gets them at the end" "grep -q '^Add-ons (follow' <<<\"\$out\" && [ \"\$(tail -n 3 <<<\"\$out\" | grep -c 'R&D __TASKS__')\" = 1 ]"
rm -rf "$D"; out=$(bp)
check "add-ons: no folder, nothing added" "! grep -q 'Add-ons' <<<\"\$out\""
# jtask recent (the brief's "ticked off lately"): an old task saved with done: true (no time) must not crash it
mkdir -p "$HB/.local/share/jarvis"
printf '{"tasks":[{"id":1,"text":"old one","added":"2026-01-01","done":true},{"id":2,"text":"fresh one","added":"%s","done":"%s"}]}' "$(date +%F)" "$(date '+%F %H:%M')" > "$HB/.local/share/jarvis/tasks.json"
out=$(HOME=$HB python3 "$KIT/modules/core/home/.local/bin/jtask" recent 2>&1); rc=$?
check "jtask recent copes with old tasks ticked off without a time" "[ $rc = 0 ] && grep -q 'fresh one' <<<\"\$out\" && ! grep -q 'old one' <<<\"\$out\""
out=$(HOME=$HB PATH="$HB/.local/bin:$PATH" timeout 10 bash "$MB" --help 2>&1); rc=$?; out2=$(HOME=$HB PATH="$HB/.local/bin:$PATH" timeout 10 bash "$MB" --helpp 2>&1); rc2=$?
check "--help prints usage and runs nothing; an unknown flag stops instead of running the real brief" "[ $rc = 0 ] && grep -q '^usage: morning-brief' <<<\"\$out\" && [ $rc2 = 2 ] && grep -q 'nothing was run' <<<\"\$out2\" && [ ! -e '$HB/Work/briefs/'\$(date +%F).md ]"
