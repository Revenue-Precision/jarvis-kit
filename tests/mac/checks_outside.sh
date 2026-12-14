# shellcheck shell=bash
# Sourced by tests/mac.sh (section 12): a first install is a team install, with a switch for each of the five things
# that means (jarvis-ctl set work|pushrule|updates|trust|send on|off); --no-team starts with all five off. An outside
# install gets no work module, no line telling Claude to push to the kit, no automatic updates, no trust for every
# folder under the work folder, and background jobs that can't send email; each is one flag or one setting away. An
# install from before the choice existed stays a team install, and uninstall takes the installer's lines out of
# ~/.claude/CLAUDE.md.
HO=$T/home-outside; mkdir -p "$HO/.claude"; printf '# my own rules\nBe brief.\n' > "$HO/.claude/CLAUDE.md"
OUT() { M env -u JARVIS_TEAM HOME="$HO" "$@"; }
on() { grep 'systemctl --user daemon-reload && systemctl --user enable --now' "$1" | grep -qw -- "$2"; }   # on LOG UNIT: would this install switch UNIT on? (a throwaway HOME enables nothing: the installer prints the units instead)
# a first install, no flag: a team install, and each of its five things can be switched off by itself
HD=$T/home-default; mkdir -p "$HD/.claude"
DEF() { M env -u JARVIS_TEAM HOME="$HD" "$@"; }
DEF "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install-default.log" 2>&1; rc=$?
check "a first install with no flag exits 0 and is a team install: work module, kit rules, updates and trust" "[ $rc = 0 ] && grep -qx 'JARVIS_TEAM=\"1\"' '$HD/.config/jarvis/kit.env' && grep -qx 'JARVIS_MODULES=\"core agents work mac\"' '$HD/.config/jarvis/kit.env' && grep -qxF '@~/.config/jarvis/kit-rules.md' '$HD/.claude/CLAUDE.md' && on '$T/install-default.log' jarvis-kit-update.timer && on '$T/install-default.log' jarvis-trust.path"
check "...and its closing notes name the five switches" "grep -q 'jarvis-ctl set <name> off' '$T/install-default.log'"
check "...jarvis-ctl status shows all five on" "[ \"\$(DEF '$HD/.local/bin/jarvis-ctl' status | jq -c '[.work,.pushrule,.updates,.trust,.send]')\" = '[true,true,true,true,true]' ]"
DEF "$HD/.local/bin/jarvis-ctl" set pushrule off; DEF "$HD/.local/bin/jarvis-ctl" set send off; DEF "$HD/.local/bin/jarvis-ctl" set updates off; DEF "$HD/.local/bin/jarvis-ctl" set trust off; DEF "$HD/.local/bin/jarvis-ctl" set work off
check "each can be switched off by itself: the kit rules line leaves CLAUDE.md and the settings are in kit.env" "! grep -qF 'kit-rules.md' '$HD/.claude/CLAUDE.md' && grep -qx 'JARVIS_KIT_RULES=\"0\"' '$HD/.config/jarvis/kit.env' && grep -qx 'JARVIS_DO_SEND=\"0\"' '$HD/.config/jarvis/kit.env' && grep -qx 'JARVIS_AUTO_UPDATE=\"0\"' '$HD/.config/jarvis/kit.env' && grep -qx 'JARVIS_TRUST_ALL=\"0\"' '$HD/.config/jarvis/kit.env' && grep -qx 'JARVIS_MODULES=\"core agents mac\"' '$HD/.config/jarvis/kit.env' && [ \"\$(DEF '$HD/.local/bin/jarvis-ctl' status | jq -c '[.work,.pushrule,.updates,.trust,.send]')\" = '[false,false,false,false,false]' ]"
: > "$FAKE_STATE/claude.log"; DEF "$HD/.local/bin/jarvis-do" --quiet --wait "Email Ana the notes" >/dev/null 2>&1
check "...with send off a background job drafts" "grep -q '^ARGS' '$FAKE_STATE/claude.log' && ! grep -q 'Gmail__send_message' '$FAKE_STATE/claude.log'"
DEF "$KIT/install.sh" --yes --no-setup-voice > "$T/install-default2.log" 2>&1
check "...and an update keeps every switch where you left it, in what is still a team install" "grep -qx 'JARVIS_TEAM=\"1\"' '$HD/.config/jarvis/kit.env' && ! grep -qF 'kit-rules.md' '$HD/.claude/CLAUDE.md' && ! on '$T/install-default2.log' jarvis-kit-update.timer && ! on '$T/install-default2.log' jarvis-trust.path && on '$T/install-default2.log' jarvis-eod.timer && grep -qx 'JARVIS_MODULES=\"core agents mac\"' '$HD/.config/jarvis/kit.env'"
DEF "$HD/.local/bin/jarvis-ctl" set pushrule on; DEF "$HD/.local/bin/jarvis-ctl" set work on
check "...switched back on: the rules line returns and the installer brings the work module back" "grep -qxF '@~/.config/jarvis/kit-rules.md' '$HD/.claude/CLAUDE.md' && grep -qx 'JARVIS_MODULES=\"core agents work mac\"' '$HD/.config/jarvis/kit.env' && [ -e '$HD/.local/bin/jarvis-backlog' ]"
check "a first install may be asked for an email once (the installer run without a person asked nothing)" "[ \"\$(DEF '$HD/.local/bin/jarvis-hello' status)\" = ask ] && [ ! -e '$HD/.local/state/jarvis/hello' ]"

OUT "$KIT/install.sh" --yes --no-setup-voice --no-team --name Sam > "$T/install-outside.log" 2>&1; rc=$?
check "a first install with --no-team exits 0 and is an outside install" "[ $rc = 0 ] && grep -qx 'JARVIS_TEAM=\"0\"' '$HO/.config/jarvis/kit.env'"
check "...without the work module" "grep -qx 'JARVIS_MODULES=\"core agents mac\"' '$HO/.config/jarvis/kit.env' && [ ! -e '$HO/.local/bin/jarvis-backlog' ]"
check "...Claude is not told to push to the kit; the Mac rules are still linked and your own lines stay" "! grep -qF 'kit-rules.md' '$HO/.claude/CLAUDE.md' && grep -qxF '@~/.config/jarvis/mac-rules.md' '$HO/.claude/CLAUDE.md' && grep -qx 'Be brief.' '$HO/.claude/CLAUDE.md'"
check "...no automatic updates and no trust for every work folder, though their unit files are there to switch on" "! on '$T/install-outside.log' jarvis-kit-update.timer && ! on '$T/install-outside.log' jarvis-trust.path && ! on '$T/install-outside.log' jarvis-trust.timer && on '$T/install-outside.log' jarvis-eod.timer && [ -f '$HO/.config/systemd/user/jarvis-kit-update.timer' ] && [ -f '$HO/.config/systemd/user/jarvis-trust.path' ]"
check "...and the closing notes say what is off and where to read how to switch it on" "grep -q 'jarvis-kit update' '$T/install-outside.log' && grep -q 'OUTSIDE-INSTALL.md' '$T/install-outside.log' && [ -f '$KIT/docs/OUTSIDE-INSTALL.md' ]"
: > "$FAKE_STATE/claude.log"
OUT "$HO/.local/bin/jarvis-do" --quiet --wait "Email Ana the notes" >/dev/null 2>&1
check "a background job there can't send email or change the calendar: it drafts" "grep -q '^ARGS' '$FAKE_STATE/claude.log' && ! grep -qE 'Gmail__send_message|Gmail__reply|Calendar__create_event|Calendar__update_event' '$FAKE_STATE/claude.log' && grep -q 'Gmail__create_draft' '$FAKE_STATE/claude.log' && grep -q 'never send an email' \"\$(ls -td '$HO'/.local/share/jarvis/jobs/*/ | head -1)prompt.txt\""
echo 'JARVIS_DO_SEND="1"' >> "$HO/.config/jarvis/kit.env"; : > "$FAKE_STATE/claude.log"
OUT "$HO/.local/bin/jarvis-do" --quiet --wait "Email Ana the notes" >/dev/null 2>&1
check "...until you say so: JARVIS_DO_SEND=1 in kit.env" "grep -q 'Gmail__send_message' '$FAKE_STATE/claude.log' && grep -q 'Calendar__create_event' '$FAKE_STATE/claude.log'"
sed -i '/^JARVIS_DO_SEND=/d' "$HO/.config/jarvis/kit.env"
# running the installer again (an update does) keeps the choice; --with switches one of the three on
OUT "$KIT/install.sh" --yes --no-setup-voice --with jarvis-kit-update.timer > "$T/install-outside2.log" 2>&1
check "installing again keeps it an outside install; --with switches on automatic updates alone" "grep -qx 'JARVIS_TEAM=\"0\"' '$HO/.config/jarvis/kit.env' && ! grep -qF 'kit-rules.md' '$HO/.claude/CLAUDE.md' && on '$T/install-outside2.log' jarvis-kit-update.timer && ! on '$T/install-outside2.log' jarvis-trust.path"
# news about Jarvis (jarvis-hello): an outside install may be asked for an email once; nothing goes unless one is given
mkdir -p "$T/hello-bin"; printf '#!/bin/bash\nprintf "%%s\\n" "$*" >> "%s"\nprintf "${HELLO_CODE:-200}"\n' "$T/hello-curl.log" > "$T/hello-bin/curl"; chmod +x "$T/hello-bin/curl"
HELLO() { M env -u JARVIS_TEAM HOME="$HO" PATH="$T/hello-bin:$FAKE:$PATH" "$HO/.local/bin/jarvis-hello" "$@"; }
check "an outside install has the email question to ask too, and the installer run without a person asked nothing" "[ \"\$(HELLO status)\" = ask ] && [ ! -e '$T/hello-curl.log' ] && [ ! -e '$HO/.local/state/jarvis/hello' ]"
HELLO send "not an address" >/dev/null 2>&1; rc=$?
check "...something that isn't an address is refused here and nothing is sent" "[ $rc = 2 ] && [ ! -e '$T/hello-curl.log' ] && [ \"\$(HELLO status)\" = ask ]"
HELLO_CODE=502 HELLO send sam@example.com >/dev/null 2>&1; rc=$?
check "...when the address can't be delivered it says so and will still ask" "[ $rc = 1 ] && [ \"\$(HELLO status)\" = ask ]"
: > "$T/hello-curl.log"; HELLO send " SAM@example.com " >/dev/null 2>&1; rc=$?
check "...a real one is sent: the address, mac and the language, nothing else, and it isn't asked again" "[ $rc = 0 ] && grep -q '{\"email\":\"sam@example.com\",\"os\":\"[a-z]*\",\"lang\":\"[a-z]*\"}' '$T/hello-curl.log' && [ \"\$(wc -l < '$T/hello-curl.log')\" -eq 1 ] && [ \"\$(HELLO status)\" = sent ]"
rm -f "$HO/.local/state/jarvis/hello"; HELLO skip
check "...saying no is remembered too" "[ \"\$(HELLO status)\" = skipped ]"
rm -f "$HO/.local/state/jarvis/hello"
OUT "$KIT/install.sh" --yes --no-setup-voice --team > "$T/install-outside3.log" 2>&1
check "--team makes it a team install: the kit rules, trust and the work module's default come with it" "grep -qx 'JARVIS_TEAM=\"1\"' '$HO/.config/jarvis/kit.env' && grep -qxF '@~/.config/jarvis/kit-rules.md' '$HO/.claude/CLAUDE.md' && on '$T/install-outside3.log' jarvis-trust.path && on '$T/install-outside3.log' jarvis-kit-update.timer"
OUT "$KIT/install.sh" --yes --no-setup-voice --no-team > "$T/install-outside4.log" 2>&1
check "--no-team takes the kit rules line out again, and only that line" "grep -qx 'JARVIS_TEAM=\"0\"' '$HO/.config/jarvis/kit.env' && ! grep -qF 'kit-rules' '$HO/.claude/CLAUDE.md' && grep -qxF '@~/.config/jarvis/mac-rules.md' '$HO/.claude/CLAUDE.md' && grep -qx 'Be brief.' '$HO/.claude/CLAUDE.md'"
OUT "$HO/.local/share/jarvis-kit/kit/bin/jarvis-kit" uninstall --yes > "$T/uninstall-outside.log" 2>&1
check "uninstall takes the installer's lines out of ~/.claude/CLAUDE.md and leaves yours" "! grep -q 'jarvis' '$HO/.claude/CLAUDE.md' && grep -qx '# my own rules' '$HO/.claude/CLAUDE.md' && grep -qx 'Be brief.' '$HO/.claude/CLAUDE.md'"

# an install from before JARVIS_TEAM existed (a kit.env without it) stays a team install when it is updated
HT=$T/home-older; mkdir -p "$HT/.config/jarvis"; printf 'JARVIS_USER_NAME="Sam"\nJARVIS_MODULES="core agents work mac"\n' > "$HT/.config/jarvis/kit.env"
M env -u JARVIS_TEAM HOME="$HT" "$KIT/install.sh" --yes --no-setup-voice > "$T/install-older.log" 2>&1
check "an install from before the choice existed stays a team install: work module, kit rules, updates and trust as they were" "grep -qx 'JARVIS_TEAM=\"1\"' '$HT/.config/jarvis/kit.env' && grep -qx 'JARVIS_MODULES=\"core agents work mac\"' '$HT/.config/jarvis/kit.env' && grep -qxF '@~/.config/jarvis/kit-rules.md' '$HT/.claude/CLAUDE.md' && on '$T/install-older.log' jarvis-kit-update.timer && on '$T/install-older.log' jarvis-trust.timer"
: > "$FAKE_STATE/claude.log"
M env -u JARVIS_TEAM HOME="$HT" "$HT/.local/bin/jarvis-do" --quiet --wait "Email Ana the notes" >/dev/null 2>&1
check "...and it is never asked for an email" "[ \"\$(M env -u JARVIS_TEAM HOME='$HT' '$HT/.local/bin/jarvis-hello' status)\" = off ]"
check "...and its background jobs may send, as before" "grep -q 'Gmail__send_message' '$FAKE_STATE/claude.log'"
