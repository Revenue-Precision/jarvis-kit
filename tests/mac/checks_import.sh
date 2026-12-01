# shellcheck shell=bash
# Sourced by tests/mac.sh (section 12): jarvis-import, bringing a Jarvis exported from Omarchy onto a Mac, for one person
# only. Everything here is made up (Sam, Acme): a small export with each kind of thing a real one has.
HI=$T/home-import; mkdir -p "$HI"
M env HOME="$HI" "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install-import.log" 2>&1
MI() { env HOME="$HI" JARVIS_OS_OVERRIDE=Darwin PATH="$FAKE:$PATH" JARVIS_HS="$FAKE/hs" FAKE_STATE="$FAKE_STATE" "$@"; }
E=$T/exp/demo-export; mkdir -p "$E"/{bin,systemd,config,briefs/demo,claude/agents,claude/skills/demo,claude/memory,plugins/panel,apps/demoapp,apps/crew/src}
OLD=/home/olduser
printf '# Jarvis -> Mac: export\nFor the Claude Code session on the Mac.\n' > "$E/README-FOR-MAC.md"
printf '#!/usr/bin/env bash\n# my own agent\ncd %s/Work/site && echo "brief: %s/Work/briefs/demo/BRIEF.md"\n' "$OLD" "$OLD" > "$E/bin/jarvis-demo-agent"
cp "$KIT/modules/core/home/.local/bin/jarvis-do" "$E/bin/jarvis-do"                              # the same as the kit's
{ cat "$KIT/modules/core/home/.local/bin/jarvis-eod"; echo "# my own change"; } > "$E/bin/jarvis-eod"   # differs from the kit's
ln -s "$OLD/.local/share/jarvis-kit/kit/bin/jarvis-kit" "$E/bin/jarvis-kit"
chmod +x "$E"/bin/jarvis-demo-agent "$E"/bin/jarvis-eod
printf '[Unit]\nDescription=My demo agent\n[Service]\nType=oneshot\nExecStart=%s/.local/bin/jarvis-demo-agent\n' "$OLD" > "$E/systemd/jarvis-demo-agent.service"
printf '[Timer]\nOnCalendar=Mon..Fri 09:30\n[Install]\nWantedBy=timers.target\n' > "$E/systemd/jarvis-demo-agent.timer"
printf '[Timer]\nOnCalendar=*-*-* 03:00\n' > "$E/systemd/jarvis-eod.timer"                    # the kit has its own
printf 'jarvis-demo-agent                  OnCalendar=Mon..Fri 09:30\n' > "$E/schedule.txt"
printf 'JARVIS_USER_NAME="Sam"\nJARVIS_COMPANY="Acme"\nJARVIS_CHROMIUM="/usr/bin/chromium"\nJARVIS_MODULES="core"\nJARVIS_DEMO_SETTING="kept"\n' > "$E/config/kit.env"
printf "# Sam's persona\n- Sam's own rule: keep it short.\n" > "$E/config/persona.md"
printf 'Names Sam uses:\n- Omarchy, Hyprland, Superwhisper.\n- Acme: the company.\n' > "$E/config/names.md"
printf '{"site": {"title": "Site", "repo": "%s/Work/site", "session": "abc-123"}}\n' "$OLD" > "$E/config/agents.json"
printf '{"mcpServers": {"hub": {"headers": {"Authorization": "Bearer <SET ON MAC>"}}}}\n' > "$E/config/mcp-hub.json"
printf '# window classes\ndiscord\nchrome-x\\.com\n' > "$E/config/focus-distractions"
echo theme > "$E/config/hud-mode"; echo '{}' > "$E/config/backlog.example.json"
printf '# Demo brief\nReports go to %s/Work/briefs/demo/.\n' "$OLD" > "$E/briefs/demo/BRIEF.md"
printf -- '---\nname: demo\n---\nA demo subagent.\n' > "$E/claude/agents/demo.md"
printf -- '---\nname: demo\n---\nA demo skill.\n' > "$E/claude/skills/demo/SKILL.md"
printf '# Memory\n- demo note\n' > "$E/claude/memory/MEMORY.md"
echo '{}' > "$E/plugins/panel/manifest.json"; echo '# Demo app' > "$E/apps/demoapp/README.md"
printf '%s\n' 'Item {' '    readonly property var blockDefs: [' \
  '        { key: "work",    title: qsTr("WORK"),      side: 0, ids: ["leads", "leads-acme"] },' \
  '        { key: "daily",   title: qsTr("EVERY DAY"), side: 1, ids: ["eod", "night"] }' '    ]' '}' > "$E/apps/crew/src/CrewMap.qml"
tar -czf "$T/exp/demo-export.tar.gz" -C "$T/exp" demo-export
cp "$HI/.config/jarvis/focus-distractions" "$T/focus.mac"; grep '^JARVIS_MODULES=' "$HI/.config/jarvis/kit.env" > "$T/modules.mac"

# a dry run first: it says what would happen and changes nothing
(cd "$HI" && find . -type f | sort | xargs sha256sum) > "$T/import-before"
MI "$HI/.local/bin/jarvis-import" --dry-run "$T/exp/demo-export.tar.gz" > "$T/import-dry.txt" 2>&1; drc=$?
check "jarvis-import --dry-run says what would happen and changes nothing" "[ $drc = 0 ] && grep -q 'dry run: nothing was changed' '$T/import-dry.txt' && grep -q 'jarvis-demo-agent' '$T/import-dry.txt' && [ \"\$(cd '$HI' && find . -type f | sort | xargs sha256sum)\" = \"\$(cat '$T/import-before')\" ]"

MI "$HI/.local/bin/jarvis-import" "$T/exp/demo-export.tar.gz" > "$T/import.txt" 2>&1; irc=$?
CJ=$HI/.config/jarvis
check "jarvis-import brings an Omarchy export into your own home folder, readable by you only" "[ $irc = 0 ] && grep -q \"Sam's own rule\" '$CJ/persona.md' && [ \"\$(stat -c %a '$CJ')\" = 700 ] && [ \"\$(stat -c %a '$CJ/persona.md')\" = 600 ] && [ \"\$(stat -c %a '$HI/Work/briefs')\" = 700 ]"
check "...what it replaced is kept beside it" "ls '$CJ'/persona.md.before-import-* >/dev/null"
check "your own scripts run through the Mac launcher, with your Mac home in place of the Linux one" "[ \"\$(head -1 '$HI/.local/bin/jarvis-demo-agent')\" = '#!/bin/bash $HI/.local/share/jarvis/mac/jrun' ] && grep -q 'cd $HI/Work/site' '$HI/.local/bin/jarvis-demo-agent' && ! grep -q '$OLD' '$HI/.local/bin/jarvis-demo-agent' && [ \"\$(stat -c %a '$HI/.local/bin/jarvis-demo-agent')\" = 700 ]"
check "the kit's own scripts are never replaced; your differing copy is kept aside to look at" "cmp -s <(tail -n +2 '$HI/.local/bin/jarvis-eod') <(tail -n +2 '$KIT/modules/core/home/.local/bin/jarvis-eod') && ls '$HI'/.local/share/jarvis/imported/*/scripts-that-differ-from-the-kit/jarvis-eod >/dev/null && ! ls '$HI'/.local/share/jarvis/imported/*/scripts-that-differ-from-the-kit/jarvis-do >/dev/null 2>&1"
check "links in the export are never followed or copied" "[ \"\$(readlink '$HI/.local/bin/jarvis-kit' 2>/dev/null)\" != '$OLD/.local/share/jarvis-kit/kit/bin/jarvis-kit' ] && grep -q 'left out (a link): .*bin/jarvis-kit' '$T/import.txt'"
check "your own schedules are put in place but NOT switched on" "[ -f '$HI/.config/systemd/user/jarvis-demo-agent.timer' ] && grep -q 'ExecStart=$HI/.local/bin/jarvis-demo-agent' '$HI/.config/systemd/user/jarvis-demo-agent.service' && [ ! -e '$HI/Library/LaunchAgents/com.jarvis.jarvis-demo-agent.plist' ] && ! MI env PATH='$HI/.local/share/jarvis/mac/shims:$FAKE:$PATH' systemctl --user is-enabled --quiet jarvis-demo-agent.timer"
check "...the kit's own schedule is left as the kit made it" "cmp -s '$HI/.config/systemd/user/jarvis-eod.timer' '$KIT/modules/core/home/.config/systemd/user/jarvis-eod.timer'"
check "...and the report lists them, with the one-machine rule for anything that sends" "grep -q 'jarvis-demo-agent.timer *OnCalendar=Mon..Fri 09:30' '$T/import.txt' && grep -q 'must run on ONE' '$T/import.txt'"
check "...and how to move each one: off on Omarchy first, then Switch On in Jarvis Chat › Agents or jarvis-agents enable <id>" "grep -q 'jarvis-demo-agent.timer *OnCalendar=Mon..Fri 09:30 *jarvis-agents enable demo-agent\$' '$T/import.txt' && grep -q 'switch it off on Omarchy first (there: systemctl --user disable' '$T/import.txt' && grep -q 'Jarvis Chat › Agents (open the agent, Switch On)' '$T/import.txt'"
check "kit.env takes your values and keeps the Mac's own modules and paths, and your comments" "grep -qx 'JARVIS_COMPANY=\"Acme\"' '$CJ/kit.env' && grep -qx 'JARVIS_DEMO_SETTING=\"kept\"' '$CJ/kit.env' && ! grep -q '/usr/bin/chromium' '$CJ/kit.env' && grep -qxF \"\$(cat '$T/modules.mac')\" '$CJ/kit.env' && grep -q '^#' '$CJ/kit.env'"
check "a file the Mac has its own version of stays the Mac's; yours is put beside it" "cmp -s '$CJ/focus-distractions' '$T/focus.mac' && grep -q discord '$CJ/focus-distractions.omarchy'"
check "the Omarchy HUD look and the kit's examples are left out" "{ [ ! -e '$CJ/hud-mode' ] || [ \"\$(cat '$CJ/hud-mode')\" != theme ]; } && grep -q 'backlog.example.json: the kit' '$T/import.txt'"
check "names.md: the Omarchy tool names become the words you say on a Mac" "grep -qx -- '- Jarvis, Claude, Hammerspoon, Superwhisper.' '$CJ/names.md' && grep -q 'Acme: the company' '$CJ/names.md'"
check "agents start fresh conversations on the Mac; their old session ids are kept" "jq -e '.site.omarchy_session == \"abc-123\" and (.site | has(\"session\") | not) and .site.repo == \"$HI/Work/site\"' '$CJ/agents.json'"
check "briefs, Claude Code agents, skills and memory land where they are used" "grep -q '$HI/Work/briefs/demo/' '$HI/Work/briefs/demo/BRIEF.md' && [ -f '$HI/.claude/agents/demo.md' ] && [ -f '$HI/.claude/skills/demo/SKILL.md' ] && [ -f \"$HI/.claude/projects/\$(printf '%s' '$HI/Work' | sed 's/[^A-Za-z0-9-]/-/g')/memory/MEMORY.md\" ]"
check "an app's source goes to your work folder; the Omarchy panel stays out" "[ -f '$HI/Work/demoapp/README.md' ] && grep -q 'plugins/' '$T/import.txt' && [ ! -e '$HI/.config/quickshell' ]"
check "the Crew app's blocks go into agents-view.json, for you only, and never the HUD look; the report points to the Agents tab and its Plain | HUD switch" "jq -e '(has(\"theme\") | not) and .groups == [{\"key\":\"work\",\"title\":\"Work\",\"side\":0,\"ids\":[\"leads\",\"leads-acme\"]},{\"key\":\"daily\",\"title\":\"Every day\",\"side\":1,\"ids\":[\"eod\",\"night\"]}]' '$CJ/agents-view.json' && [ \"\$(stat -c %a '$CJ/agents-view.json')\" = 600 ] && [ ! -e '$CJ/crew.json' ] && grep -q \"Your scheduled agents are in Jarvis Chat's Agents tab\" '$T/import.txt' && grep -q \"the Crew app's blocks (Work, Every day) came across\" '$T/import.txt' && grep -q 'It starts in the Plain look. The Crew app.s dark look is HUD: pick it in the tab.s Plain | HUD switch' '$T/import.txt' && ! grep -qi 'with the HUD look' '$T/import.txt' && ! grep -q 'Crew is part of' '$T/import.txt' && [ -f '$HI/Work/crew/src/CrewMap.qml' ]"
check "the report says what is still to do (the token, secrets) and is kept, for you only" "grep -q '<SET ON MAC>' '$T/import.txt' && grep -q 'secrets.env' '$T/import.txt' && f=\$(ls '$HI'/.local/share/jarvis/imported/*/IMPORT-REPORT.md | head -1) && [ \"\$(stat -c %a \"\$f\")\" = 600 ] && [ \"\$(stat -c %a \"\$(dirname \"\$f\")\")\" = 700 ]"
cp "$HI/.local/bin/jarvis-demo-agent" "$T/demo-agent.1"
MI "$HI/.local/bin/jarvis-import" "$T/exp/demo-export.tar.gz" > "$T/import2.txt" 2>&1
check "running it again changes nothing more" "cmp -s '$HI/.local/bin/jarvis-demo-agent' '$T/demo-agent.1' && grep -q 'persona.md: already the same' '$T/import2.txt' && [ \"\$(ls '$CJ'/persona.md.before-import-* | wc -l)\" = 1 ] && grep -q 'agents-view.json already has your own blocks, so it was kept as it is' '$T/import2.txt' && jq -e 'has(\"theme\") | not' '$CJ/agents-view.json'"
# merged into an agents-view.json you already have: your blocks and your look win, only what is missing is added
echo '{"groups": [{"key": "mine", "title": "Mine", "side": 0, "ids": ["eod"]}]}' > "$CJ/agents-view.json"
MI "$HI/.local/bin/jarvis-import" "$T/exp/demo-export.tar.gz" > "$T/import3.txt" 2>&1; cp "$CJ/agents-view.json" "$T/av-after3.json"
echo '{"theme": "plain"}' > "$T/av-plain.json"; cp "$T/av-plain.json" "$CJ/agents-view.json"
MI "$HI/.local/bin/jarvis-import" "$T/exp/demo-export.tar.gz" > "$T/import4.txt" 2>&1
check "an agents-view.json you have keeps your blocks (and gets no look), or keeps your look (and gets the blocks)" "grep -q 'agents-view.json already has your own blocks, so it was kept as it is' '$T/import3.txt' && jq -e '(has(\"theme\") | not) and (.groups | map(.key)) == [\"mine\"]' '$T/av-after3.json' && grep -q \"the Crew app's blocks (Work, Every day) came across → ~/.config/jarvis/agents-view.json\" '$T/import4.txt' && jq -e '.theme == \"plain\" and (.groups | map(.key)) == [\"work\",\"daily\"]' '$CJ/agents-view.json'"
check "...and the report's next steps name the blocks the file really has and where HUD is (never switched to it)" "grep -q 'Agents tab (Map, Cards or List), in your own blocks (~/.config/jarvis/agents-view.json). It starts in the Plain look' '$T/import3.txt' && grep -q 'Agents tab (Map, Cards or List), in the blocks you had in the Crew app (~/.config/jarvis/agents-view.json). It starts in the Plain look' '$T/import4.txt' && ! grep -qi 'with the HUD look' '$T/import3.txt' '$T/import4.txt'"
echo '{"theme": "hud"}' > "$CJ/agents-view.json"
MI "$HI/.local/bin/jarvis-import" "$T/exp/demo-export.tar.gz" > "$T/import4b.txt" 2>&1
check "...a HUD look you picked yourself is kept, and the report says so" "jq -e '.theme == \"hud\" and (.groups | length) == 2' '$CJ/agents-view.json' && grep -q 'It keeps the HUD look you picked' '$T/import4b.txt'"
cp "$T/av-plain.json" "$CJ/agents-view.json"; MI "$HI/.local/bin/jarvis-import" "$T/exp/demo-export.tar.gz" > /dev/null 2>&1
cp "$CJ/agents-view.json" "$T/av-after4.json"; echo '{"theme": "plain", "groups": [' > "$CJ/agents-view.json"   # one that can't be read: left as it is
MI "$HI/.local/bin/jarvis-import" "$T/exp/demo-export.tar.gz" > "$T/import5.txt" 2>&1
check "...one that can't be read is left alone, and the next steps say so (no look claimed)" "[ \"\$(cat '$CJ/agents-view.json')\" = '{\"theme\": \"plain\", \"groups\": [' ] && grep -q \"agents-view.json couldn't be read, so it was left as it is and the Crew app's blocks were not copied in\" '$T/import5.txt' && ! grep -qi 'HUD look' '$T/import5.txt'"
cp "$T/av-after4.json" "$CJ/agents-view.json"
python3 - "$T/exp/evil.tar.gz" <<'PY'
import io, sys, tarfile
with tarfile.open(sys.argv[1], "w:gz") as t:
    for name in ("evil-export/README-FOR-MAC.md", "evil-export/config/persona.md", "../escaped.txt", "/tmp/jarvis-import-abs.txt"):
        data = b"x\n"; i = tarfile.TarInfo(name); i.size = len(data); t.addfile(i, io.BytesIO(data))
PY
MI "$HI/.local/bin/jarvis-import" "$T/exp/evil.tar.gz" > "$T/import-evil.txt" 2>&1
check "an archive with ../ or absolute paths: those files are left out, nothing is written outside" "[ ! -e '$T/exp/escaped.txt' ] && [ ! -e \"\$(dirname '$HI')/escaped.txt\" ] && [ ! -e /tmp/jarvis-import-abs.txt ] && grep -q 'unsafe path' '$T/import-evil.txt'"
check "install-mac.sh --import installs, then brings the export in" "grep -q 'next_is_import=1' '$KIT/install-mac.sh' && grep -q 'jarvis-import\" \"\$IMPORT\"' '$KIT/install-mac.sh'"
check "jarvis-import refuses before Jarvis for Mac is installed, and says what to do" "out=\$(env HOME='$T/empty-home' python3 '$KIT/modules/mac/home/.local/bin/jarvis-import' '$T/exp/demo-export.tar.gz' 2>&1); echo \"\$out\" | grep -q 'install Jarvis for Mac first'"
