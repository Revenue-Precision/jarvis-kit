#!/usr/bin/env bash
export JARVIS_WEEKEND=1   # agent-run tests must not depend on the day of the week (weekends-off guard)
# tests/run.sh — dry run, then real installs into throwaway HOMEs (never your own): core only, then everything with
# a private profile folder (if present), then the headless server profile (tests/server.sh). Checks templates are filled, no /home/<you> path or
# secret is left, doctor runs, uninstall restores, and the server's guardrails actually hold.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2
KIT=$PWD; ME_HOME=$HOME; pass=0; failn=0
T=${TEST_TMP:-$(mktemp -d)}
ok()   { echo "  PASS $*"; pass=$((pass+1)); }
bad()  { echo "  FAIL $*"; failn=$((failn+1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
leftovers() {   # $1 = HOME: author paths, unfilled placeholders, key-like strings in what was installed
  local h=$1
  # (kit.env and mcp-browser.json may hold this machine's real tool paths from `command -v`, e.g. a mise-installed playwright-mcp)
  grep -rI -- "$ME_HOME/" "$h" 2>/dev/null | grep -v '/.local/share/jarvis-kit/' | grep -v '/.config/jarvis/kit.env:' \
    | grep -vF "\"$(command -v playwright-mcp 2>/dev/null || echo NONE)\"" | cut -d: -f1 | sort -u
  grep -rIl '@@[A-Z_]*@@' "$h/.config" "$h/.local/bin" "$h/.local/share/brief" 2>/dev/null | grep -v 'backlog.example' 
  grep -rIlE 'sk_(live|test)_[A-Za-z0-9]{8,}|AIza[0-9A-Za-z_-]{20,}|ghp_[A-Za-z0-9]{20,}|xox[abpr]-|eyJ[A-Za-z0-9_-]{10,}\.' "$h" 2>/dev/null
}

echo "== 1. ./install.sh --dry-run (your real HOME; must change nothing)"
before=$(find "$ME_HOME/.config/jarvis" "$ME_HOME/.config/hypr" "$ME_HOME/.local/bin" "$ME_HOME/.config/systemd/user" -maxdepth 1 -newer "$KIT/install.sh" 2>/dev/null | sort | md5sum)
out=$(./install.sh --dry-run --yes --modules core,agents,work,desktop 2>&1); rc=$?
after=$(find "$ME_HOME/.config/jarvis" "$ME_HOME/.config/hypr" "$ME_HOME/.local/bin" "$ME_HOME/.config/systemd/user" -maxdepth 1 -newer "$KIT/install.sh" 2>/dev/null | sort | md5sum)
check "dry run exits 0" "[ $rc = 0 ]"
check "dry run printed its plan" "grep -q 'dry-run' <<<\"\$out\""
check "dry run wrote nothing" "[ '$before' = '$after' ] && [ ! -e '$ME_HOME/.config/hypr/jarvis-kit.lua' ] && [ ! -e '$ME_HOME/.local/share/jarvis-kit/manifest' ]"
echo "$out" > "$T/dry-run.log"

echo "== 2. core only into a throwaway HOME"
H1=$T/home-core; mkdir -p "$H1"
HOME=$H1 ./install.sh --modules core --yes --no-systemd --no-plugins --name Sam --voice af_heart > "$T/core.log" 2>&1; rc=$?
check "install exits 0" "[ $rc = 0 ]"
check "kit.env written with the answers" "grep -q '^JARVIS_USER_NAME=\"Sam\"' '$H1/.config/jarvis/kit.env' && grep -q '^JARVIS_MODULES=\"core\"' '$H1/.config/jarvis/kit.env'"
check "persona rendered" "grep -q \"You are Jarvis, Sam's personal assistant\" '$H1/.config/jarvis/persona.md'"
check "voice set" "[ \"\$(cat '$H1/.config/say/voice')\" = af_heart ]"
check "scripts executable" "[ -x '$H1/.local/bin/say' ] && [ -x '$H1/.local/bin/jarvis-brief' ] && [ -x '$H1/.local/bin/voice-command' ]"
check "core only (no agents/work/desktop/self files)" "[ ! -e '$H1/.local/bin/jarvis-agent' ] && [ ! -e '$H1/.local/bin/jarvis-reply' ] && [ ! -e '$H1/.local/bin/window-down' ] && [ ! -e '$H1/.local/bin/jarvis-self-timeline' ]"
check "units copied, none enabled" "[ -f '$H1/.config/systemd/user/brief-watch.service' ] && [ ! -d '$H1/.config/systemd/user/default.target.wants' ]"
check "keybindings file written (core keys)" "grep -q 'Voice command (hold to talk)' '$H1/.config/hypr/jarvis-kit.lua' && ! grep -q 'switcher' '$H1/.config/hypr/jarvis-kit.lua'"
check "jarvis-kit command installed" "[ -L '$H1/.local/bin/jarvis-kit' ] && [ -x '$H1/.local/share/jarvis-kit/kit/bin/jarvis-kit' ]"
l=$(leftovers "$H1"); check "no author paths / placeholders / secrets left" "[ -z \"\$l\" ]" || echo "$l" | sed 's/^/      /'
check "no other user's /home path in installed scripts" "! grep -rIE '/home/[a-z]' '$H1/.local/bin' '$H1/.config' --exclude=kit.env -l | grep -v jarvis-kit/ | grep -q ."
HOME=$H1 "$H1/.local/bin/jarvis-kit" doctor > "$T/core-doctor.log" 2>&1
check "doctor runs and reports" "grep -q 'Settings' '$T/core-doctor.log' && grep -q 'name: Sam' '$T/core-doctor.log'"
# a script actually reads kit.env: jtask round trip + jarvis-brief title helper
check "jtask works in the new HOME" "HOME='$H1' '$H1/.local/bin/jtask' add 'try the kit' >/dev/null && HOME='$H1' '$H1/.local/bin/jtask' count | grep -qx 1"
check "render is idempotent" "HOME='$H1' '$H1/.local/bin/jarvis-kit' render > '$T/render.log' 2>&1 && ! grep -q updated '$T/render.log'"
sed -i 's/^JARVIS_USER_NAME=.*/JARVIS_USER_NAME="Robin"/' "$H1/.config/jarvis/kit.env"
HOME=$H1 "$H1/.local/bin/jarvis-kit" render > "$T/render2.log" 2>&1
check "render picks up a kit.env change (and backs up)" "grep -q \"Robin's personal assistant\" '$H1/.config/jarvis/persona.md' && ls '$H1/.local/share/jarvis-kit/backups/' | grep -q render-"
# your own lines in a template (persona.md) survive render: the kit's version goes next to it as persona.md.kit-new
echo '- Call me Captain.' >> "$H1/.config/jarvis/persona.md"
printf '# my own note\n# JARVIS_TRY="later"\n' >> "$H1/.config/jarvis/kit.env"
sed -i 's/^JARVIS_USER_NAME=.*/JARVIS_USER_NAME="Kim"/' "$H1/.config/jarvis/kit.env"
HOME=$H1 "$H1/.local/bin/jarvis-kit" render > "$T/render3.log" 2>&1
check "render keeps a template you edited and writes the kit's version next to it" "grep -q 'Call me Captain' '$H1/.config/jarvis/persona.md' && grep -q \"Kim's personal assistant\" '$H1/.config/jarvis/persona.md.kit-new' && grep -q 'persona.md has your own edits' '$T/render3.log'"
check "...while a template you never edited follows kit.env (and its checksum is recorded)" "grep -q Kim '$H1/.config/jarvis/names.md' && grep -qF \"\$(sha256sum '$H1/.config/jarvis/names.md')\" '$H1/.local/share/jarvis-kit/installed.sha256'"
HOME=$H1 "$H1/.local/bin/jarvis-kit" take persona.md > "$T/take-persona.log" 2>&1
check "take restores a template (filled from kit.env) and clears the .kit-new" "grep -q \"Kim's personal assistant\" '$H1/.config/jarvis/persona.md' && ! grep -q 'Call me Captain' '$H1/.config/jarvis/persona.md' && [ ! -e '$H1/.config/jarvis/persona.md.kit-new' ] && ! grep -q '@@' '$H1/.config/jarvis/persona.md'"
HOME=$H1 ./install.sh --modules core --yes --no-systemd --no-plugins --name Sam --voice af_heart > "$T/core-again.log" 2>&1
check "installing again edits kit.env in place: your comments stay, a changed value is rewritten where it was" "grep -qx '# my own note' '$H1/.config/jarvis/kit.env' && grep -qx '# JARVIS_TRY=\"later\"' '$H1/.config/jarvis/kit.env' && grep -qx 'JARVIS_USER_NAME=\"Sam\"' '$H1/.config/jarvis/kit.env' && [ \"\$(grep -c '^JARVIS_USER_NAME=' '$H1/.config/jarvis/kit.env')\" = 1 ] && [ \"\$(tail -1 '$H1/.config/jarvis/kit.env')\" = '# JARVIS_TRY=\"later\"' ]"

check "doctor ends with a numbered list of plain fixes" "grep -qE '^  1\. .+: .+' '$T/core-doctor.log'"
HOME=$H1 "$H1/.local/bin/jarvis-kit" doctor --summary > "$T/core-doctor-sum.log" 2>&1
check "doctor --summary prints only the fix list" "! grep -q 'Settings' '$T/core-doctor-sum.log' && grep -q 'to fix, in this order' '$T/core-doctor-sum.log'"
check "the jarvis command is installed and helps" "[ -x '$H1/.local/bin/jarvis' ] && HOME='$H1' '$H1/.local/bin/jarvis' help | grep -q 'jarvis doctor'"
check "setup and day-one guides ship with the installed kit" "[ -f '$H1/.local/share/jarvis-kit/kit/docs/START-HERE.md' ] && [ -f '$H1/.local/share/jarvis-kit/kit/docs/FIRST-10-MINUTES.md' ]"

echo "== 2b. interactive first install: two questions, then the recommended setup"
if command -v script >/dev/null; then
  HS=$T/home-simple; mkdir -p "$HS"
  printf 'Robin\nPartner: sales and client calls\n' | HOME=$HS script -qec "./install.sh --no-systemd --no-plugins" /dev/null > "$T/simple.log" 2>&1; rc=$?
  check "interactive install exits 0" "[ $rc = 0 ]"
  check "asks only name and one line about you" "[ \"\$(grep -oE '\\]: |\\[[yY]/[nN]\\]|\\(Enter to skip\\): ' '$T/simple.log' | wc -l)\" -le 2 ]"
  check "kit.env has the answers and the recommended modules" "grep -q '^JARVIS_USER_NAME=\"Robin\"' '$HS/.config/jarvis/kit.env' && grep -q '^JARVIS_USER_CONTEXT=\"Partner: sales and client calls\"' '$HS/.config/jarvis/kit.env' && grep -q '^JARVIS_MODULES=\"core agents work desktop\"' '$HS/.config/jarvis/kit.env'"
  check "ends with plain next steps" "grep -q 'jarvis tips' '$T/simple.log'"
  check "no voice download or app build outside your own HOME" "[ ! -e '$HS/.local/share/kokoro/kokoro-v1.0.onnx' ] && ! grep -q 'Building jarvis-chat' '$T/simple.log'"
else echo "   skipped: no script(1) for a fake terminal"; fi

echo "== 2c. personal features (self module): off by default, then each one switched on"
HP=$T/home-personal; mkdir -p "$HP"; JP="$KIT/modules/self/home/.local/bin/jarvis-personal"
check "off by default: the brief gets nothing" "[ -z \"\$(HOME='$HP' python3 '$JP' brief)\" ] && [ -z \"\$(HOME='$HP' python3 '$JP' context)\" ]"
check "off by default: tick does nothing, no question pending" "HOME='$HP' python3 '$JP' tick && ! HOME='$HP' python3 '$JP' pending"
mkdir -p "$HP/.config/jarvis/personal" "$HP/bin"
printf '#!/bin/sh\necho "%s 20"\n' "$(date -d yesterday +%F)" > "$HP/bin/mins"; chmod +x "$HP/bin/mins"
cat > "$HP/.config/jarvis/personal/settings.env" <<EOS
JARVIS_PERSONAL="dates learner"
JARVIS_LEARNER_NAME="Robin"
JARVIS_LEARNER_DOB=2018-10-02
JARVIS_LEARNER_TARGET="15-30"
JARVIS_LEARNER_START=$(date -d '10 days ago' +%F)
JARVIS_LEARNER_CMD="$HP/bin/mins"
EOS
printf '%s\tRobin'"'"'s birthday\tborn=2018\n%s\tCar MOT due\n' "$(date -d '+5 days' +%m-%d)" "$(date -d '+30 days' +%F)" > "$HP/.config/jarvis/personal/dates.tsv"
out=$(HOME=$HP python3 "$JP" brief)
check "dates: the 7-day reminder, with the age" "grep -q \"Robin's birthday (turns\" <<<\"\$out\" && grep -q 'in 5 days' <<<\"\$out\" && ! grep -q MOT <<<\"\$out\""
check "dates: told once, not again the same window" "! HOME='$HP' python3 '$JP' brief | grep -q 'birthday'"
check "learner: minutes vs target" "grep -q 'Robin: 20 min yesterday vs 15-30 min target (on target)' <<<\"\$out\""
mkdir -p "$HP/.local/state/jarvis/personal"
echo "{\"date\":\"$(date +%F)\",\"topic\":\"hobbies\",\"questions\":[\"What do you do on Saturdays?\",\"Any old project to revive?\"],\"i\":0,\"tries\":1,\"asked_at\":$(date +%s)}" > "$HP/.local/state/jarvis/personal/interview.json"
check "interview: a question is waiting" "HOME='$HP' python3 '$JP' pending"
check "interview: an answer is noted and the next question follows" "HOME='$HP' python3 '$JP' answer 'football and the park' | grep -q 'Any old project'"
check "interview: skip ends it, answer in the profile, skip not" "HOME='$HP' python3 '$JP' answer skip >/dev/null && ! HOME='$HP' python3 '$JP' pending && grep -q 'football and the park' '$HP/.local/share/jarvis/self/profile.md' && ! grep -q 'Any old project' '$HP/.local/share/jarvis/self/profile.md'"

echo "== 2d. jarvis-trust: work folders trusted in ~/.claude.json, nothing else touched"
JT=$H1/.local/bin/jarvis-trust
check "installed, and the core module enables its path + timer units" "[ -x '$JT' ] && [ -f '$H1/.config/systemd/user/jarvis-trust.path' ] && grep -q 'jarvis-trust.path jarvis-trust.timer' modules/core/module.conf"
check "no ~/.claude.json yet: does nothing, creates nothing" "HOME='$H1' '$JT' -q && [ ! -e '$H1/.claude.json' ]"
mkdir -p "$H1/Work/app/src" "$H1/Work/plain/sub/deeper" "$H1/Work/app/node_modules/x" "$H1/.local/share/jarvis/agents/app"
git -C "$H1/Work/app" init -q
printf '{\n  "oauthAccount": {"accessToken": "TOKEN-DO-NOT-PRINT"},\n  "numStartups": 7,\n  "projects": {\n    "%s/Work/app": {"allowedTools": ["Bash(ls)"], "hasTrustDialogAccepted": false},\n    "/elsewhere": {"hasTrustDialogAccepted": true}\n  }\n}\n' "$H1" > "$H1/.claude.json"; chmod 600 "$H1/.claude.json"
HOME=$H1 "$JT" --check -q; rc=$?
check "--check: exit 1 while folders aren't trusted, and writes nothing" "[ $rc = 1 ] && ! grep -q '\"$H1/Work\"' '$H1/.claude.json'"
out=$(HOME=$H1 "$JT" 2>&1); rc=$?
P() { jq -r --arg k "$1" '.projects[$k].hasTrustDialogAccepted // false' "$H1/.claude.json"; }
check "scan: exits 0 and never prints the file's contents" "[ $rc = 0 ] && ! grep -q TOKEN <<<\"\$out\" && grep -q 'trusted: ' <<<\"\$out\""
check "scan: root, git repo root, plain folders and agent folders trusted" "[ \"\$(P '$H1/Work')\" = true ] && [ \"\$(P '$H1/Work/app')\" = true ] && [ \"\$(P '$H1/Work/plain/sub/deeper')\" = true ] && [ \"\$(P '$H1/.local/share/jarvis/agents/app')\" = true ]"
check "scan: not inside a repo, not node_modules, never HOME" "[ \"\$(P '$H1/Work/app/src')\" = false ] && [ \"\$(P '$H1/Work/app/node_modules')\" = false ] && [ \"\$(P '$H1')\" = false ]"
check "other fields and the folder's own settings kept, mode 600" "jq -e '.oauthAccount.accessToken==\"TOKEN-DO-NOT-PRINT\" and .numStartups==7 and .projects[\"/elsewhere\"].hasTrustDialogAccepted and (.projects[\"$H1/Work/app\"].allowedTools==[\"Bash(ls)\"])' '$H1/.claude.json' >/dev/null && [ \"\$(stat -c %a '$H1/.claude.json')\" = 600 ]"
check "a backup of the old file was kept (mode 600)" "f=\$(ls '$H1/.local/state/jarvis/claude-json-backups/'claude.json.* | head -1) && grep -q '\"numStartups\": 7' \"\$f\" && [ \"\$(stat -c %a \"\$f\")\" = 600 ]"
m1=$(stat -c %Y.%s "$H1/.claude.json"); HOME=$H1 "$JT" -q; m2=$(stat -c %Y.%s "$H1/.claude.json")
check "second run: nothing to do, file not rewritten; --check exits 0" "[ '$m1' = '$m2' ] && HOME='$H1' '$JT' --check -q"
mkdir -p "$H1/Work/app/src/feature" "$H1/extra"
check "explicit folders (cwd / --add-dir): the folder itself and its repo root" "HOME='$H1' '$JT' -q '$H1/Work/app/src/feature' '$H1/extra' && [ \"\$(P '$H1/Work/app/src/feature')\" = true ] && [ \"\$(P '$H1/extra')\" = true ]"
check "launch scripts call it before starting claude" "grep -q 'jarvis-trust' '$H1/.local/bin/jarvis-claude' && grep -q 'jarvis-trust' modules/agents/home/.local/bin/jarvis-agent && grep -q 'jarvis-trust' modules/agents/home/.local/bin/jarvis-session"
rm -rf "$H1/Work" "$H1/extra" "$H1/.claude.json" "$H1/.local/state/jarvis/claude-json-backups" "$H1/.local/share/jarvis/agents/app"

echo "== 3. uninstall from that HOME restores it"
mkdir -p "$T/home-pre/.config/jarvis"; H2=$T/home-pre; echo "my own persona" > "$H2/.config/jarvis/persona.md"
mkdir -p "$H2/.config/hypr"; printf 'require("hypr.bindings")\n' > "$H2/.config/hypr/hyprland.lua"; cp "$H2/.config/hypr/hyprland.lua" "$T/hyprland.orig"
mkdir -p "$H2/.local/bin"; echo '#!/bin/sh' > "$H2/.local/bin/say"; cp "$H2/.local/bin/say" "$T/say.orig"
HOME=$H2 ./install.sh --modules core,desktop --yes --no-systemd --no-plugins --name Kim > "$T/pre.log" 2>&1
check "kept the existing persona" "[ \"\$(cat '$H2/.config/jarvis/persona.md')\" = 'my own persona' ]"
check "added the include to hyprland.lua" "grep -q 'hypr.jarvis-kit' '$H2/.config/hypr/hyprland.lua'"
check "replaced say (backed up)" "! cmp -s '$H2/.local/bin/say' '$T/say.orig' && grep -rq '' '$H2/.local/share/jarvis-kit/backups'"
HOME=$H2 "$H2/.local/bin/jarvis-kit" uninstall --yes > "$T/uninstall.log" 2>&1
check "uninstall restored say" "cmp -s '$H2/.local/bin/say' '$T/say.orig'"
check "uninstall restored hyprland.lua" "cmp -s '$H2/.config/hypr/hyprland.lua' '$T/hyprland.orig'"
check "uninstall removed kit files" "[ ! -e '$H2/.local/bin/jarvis-brief' ] && [ ! -e '$H2/.config/hypr/jarvis-kit.lua' ] && [ ! -e '$H2/.local/bin/jarvis-kit' ] && [ ! -e '$H2/.config/jarvis/kit.env' ]"
check "uninstall kept your persona" "[ \"\$(cat '$H2/.config/jarvis/persona.md')\" = 'my own persona' ]"

echo "== 4. everything + a private profile folder into a throwaway HOME"
# A private preset folder lives outside the repo (default ../jarvis-profile-alex, or JARVIS_TEST_PROFILE); skipped if absent.
PROF=${JARVIS_TEST_PROFILE:-$(cd .. && pwd)/jarvis-profile-alex}
if [ -d "$PROF" ]; then
H3=$T/home-alex; mkdir -p "$H3"
HOME=$H3 ./install.sh --profile "$PROF" --modules core,agents,work,desktop,self --yes --no-systemd --no-plugins > "$T/alex.log" 2>&1; rc=$?
check "install exits 0" "[ $rc = 0 ]"
check "profile persona installed" "grep -q 'CTO at' '$H3/.config/jarvis/persona.md'"
check "profile keybindings (exact)" "grep -q 'Screenshot' '$H3/.config/hypr/jarvis-kit.lua' && ! grep -q 'jarvis-kit: skipped' '$H3/.config/hypr/jarvis-kit.lua'"
check "agents.json has no session ids" "! grep -q session\\\" '$H3/.config/jarvis/agents.json'"
check "report fixer configured via kit.env" "grep -q '^JARVIS_FIXER_ID=\"emily-fixer\"' '$H3/.config/jarvis/kit.env'"
check "mcp config rendered with this HOME" "grep -q '$H3/.local/share/jarvis/browser' '$H3/.config/jarvis/mcp-browser.json'"
check "self module files present" "[ -x '$H3/.local/bin/jarvis-self-timeline' ] && [ -f '$H3/.config/jarvis/self-idle/shell.qml' ] && [ -x '$H3/.local/bin/jarvis-personal' ] && [ -f '$H3/.config/systemd/user/jarvis-personal.timer' ]"
l=$(leftovers "$H3"); check "no author paths / placeholders / secrets left" "[ -z \"\$l\" ]" || echo "$l" | sed 's/^/      /'
check "python scripts compile" "for f in jtask jarvis-backlog jarvis-autopilot jarvis-self-report jarvis-self-timeline jarvis-personal jarvis-whereami jarvis-insights jarvis-stats jarvis-nudge jarvis-parity-daily; do python3 -c 'import ast,sys;ast.parse(open(sys.argv[1]).read())' '$H3/.local/bin/'\$f || exit 1; done"
check "bash scripts parse" "for f in \$(grep -lE '^#!.*bash' '$H3'/.local/bin/*); do bash -n \"\$f\" || exit 1; done"
check "jarvis-backlog reads backlog.json" "HOME='$H3' python3 '$H3/.local/bin/jarvis-backlog' list --json | grep -qx '\\[\\]'"
check "report fixer exits quietly when its repo is missing" "HOME='$H3' '$H3/.local/bin/jarvis-report-fixer' 2>&1 | grep -q \"isn't configured\""
check "parity check does nothing without its config" "HOME='$H3' python3 '$H3/.local/bin/jarvis-parity-daily' --dry 2>&1 | grep -q 'nothing to do'"

else echo "   skipped: no private profile at $PROF"; fi

echo "== 5. --profile server into a throwaway HOME (headless; notifier dry-run; fake claude/gh, local git remote)"
. "$KIT/tests/server.sh"

echo "== 5b. jarvis-deploy (Vercel deploy hooks + fallback; fake vercel/gh)"
. "$KIT/tests/deploy.sh"

echo "== 5c. jarvis-release (merges release PRs as the Vercel owner; fake gh/vercel/systemctl)"
. "$KIT/tests/release.sh"

echo "== 5d. Jarvis for Mac on a pretend Mac (tests/mac.sh: installer, stand-ins, launchd, hooks, Needs you, routines, Hammerspoon mock)"
if bash "$KIT/tests/mac.sh" > "$T/mac.log" 2>&1; then macrc=0; else macrc=1; fi
grep -E '^  FAIL|^  SKIP|^RESULT' "$T/mac.log" | sed 's/^/   /'
check "tests/mac.sh passes ($(grep -c '^  PASS' "$T/mac.log") checks)" "[ $macrc = 0 ]"

echo "== 6. jarvis-kit update: pulls from GitHub (a local remote here), applies, keeps files you edited"
U=$T/upd; HU=$U/home; mkdir -p "$U/src" "$HU"
(cd "$KIT" && tar --exclude=.git -cf - .) | tar -C "$U/src" -xf -
git -C "$U/src" init -q -b main && git -C "$U/src" add -A && git -C "$U/src" -c user.name=t -c user.email=t@t commit -qm base
git clone -q --bare "$U/src" "$U/origin.git" && git clone -q "$U/origin.git" "$U/clone"
(cd "$U/clone" && HOME=$HU ./install.sh --modules core --yes --no-systemd --no-plugins --name Sam --voice af_heart > "$T/upd-install.log" 2>&1)
check "install records where it came from + checksums" "grep -q 'KIT_REPO=' '$HU/.local/share/jarvis-kit/source' && [ -s '$HU/.local/share/jarvis-kit/installed.sha256' ]"
echo '# my own tweak' >> "$HU/.local/bin/jarvis-eod"                      # you edited one kit script
echo '# new upstream line' >> "$U/src/modules/core/home/.local/bin/jarvis-eod"   # upstream changed it too
echo '# upstream fix' >> "$U/src/modules/core/home/.local/bin/jarvis-brief"     # and another you didn't touch
git -C "$U/src" -c user.name=t -c user.email=t@t commit -qam "upstream fix" && git -C "$U/src" push -q "$U/origin.git" main
HOME=$HU "$HU/.local/bin/jarvis-kit" update --check > "$T/upd-check.log" 2>&1
check "update --check lists the new change, applies nothing" "grep -q 'upstream fix' '$T/upd-check.log' && ! grep -q 'upstream fix' '$HU/.local/bin/jarvis-brief'"
HOME=$HU "$HU/.local/bin/jarvis-kit" update > "$T/upd.log" 2>&1; rc=$?
check "update exits 0" "[ $rc = 0 ]"
check "untouched script updated" "grep -q '# upstream fix' '$HU/.local/bin/jarvis-brief'"
check "your edited script kept as yours, and the report says so" "grep -q '# my own tweak' '$HU/.local/bin/jarvis-eod' && ! grep -q 'new upstream line' '$HU/.local/bin/jarvis-eod' && grep -q 'jarvis-eod' '$HU/.local/share/jarvis-kit/last-update.md'"
check "installed kit copy refreshed" "grep -q '# upstream fix' '$HU/.local/share/jarvis-kit/kit/modules/core/home/.local/bin/jarvis-brief'"
echo '# second' >> "$U/src/README.md"; git -C "$U/src" -c user.name=t -c user.email=t@t commit -qam second && git -C "$U/src" push -q "$U/origin.git" main
HOME=$HU "$HU/.local/bin/jarvis-kit" update > "$T/upd2.log" 2>&1
check "still yours on the next update" "grep -q '# my own tweak' '$HU/.local/bin/jarvis-eod'"
HOME=$HU "$HU/.local/bin/jarvis-kit" update > "$T/upd3.log" 2>&1
check "nothing new: up to date" "grep -q 'up to date' '$T/upd3.log'"
# an install from before updates existed (no checksums, no source file), already pulled: run from the clone once
HB=$U/home-old; mkdir -p "$HB"
(cd "$U/clone" && HOME=$HB ./install.sh --modules core --yes --no-systemd --no-plugins --name Sam --voice af_heart > "$T/upd-old.log" 2>&1)
rm -f "$HB/.local/share/jarvis-kit/installed.sha256" "$HB/.local/share/jarvis-kit/source"
echo '# fil tweak' >> "$HB/.local/bin/jarvis-brief"
HOME=$HB "$U/clone/bin/jarvis-kit" update > "$T/upd-boot.log" 2>&1; rc=$?
check "first update on an older install: runs from the clone, keeps edits, records checksums" "[ $rc = 0 ] && grep -q '# fil tweak' '$HB/.local/bin/jarvis-brief' && grep -q jarvis-brief '$HB/.local/share/jarvis-kit/last-update.md' && [ -s '$HB/.local/share/jarvis-kit/installed.sha256' ] && grep -q KIT_REPO '$HB/.local/share/jarvis-kit/source'"

echo "== 6b. jarvis-kit update rebuilds the desktop apps you have (fake pacman/makepkg/sudo/pgrep)"
FB=$U/fakebin; HD=$U/home-desk; mkdir -p "$FB" "$HD"; FDB=$U/pkgdb; FLOG=$U/fake.log; : > "$FLOG"
cat > "$FB/pacman" <<'EOF'
#!/bin/bash
case $1 in
  -Q) grep "^$2 " "$FAKE_PKGDB" || exit 1 ;;
  -U) shift; echo "pacman -U $*" >> "$FAKE_LOG"
      for f in "$@"; do [ -f "$f" ] || continue; read -r n v < "$f"; grep -v "^$n " "$FAKE_PKGDB" > "$FAKE_PKGDB.t"; echo "$n $v" >> "$FAKE_PKGDB.t"; mv "$FAKE_PKGDB.t" "$FAKE_PKGDB"; done ;;
  *) exit 1 ;;
esac
EOF
cat > "$FB/makepkg" <<'EOF'
#!/bin/bash
. ./PKGBUILD
f=$PWD/$pkgname-$pkgver-$pkgrel-x86_64.pkg.tar.zst
if [ "${1:-}" = --packagelist ]; then echo "$PWD/$pkgname-debug-$pkgver-$pkgrel-x86_64.pkg.tar.zst"; echo "$f"; exit 0; fi
echo "makepkg $pkgname $*" >> "$FAKE_LOG"
echo "$pkgname $pkgver-$pkgrel" > "$f"
EOF
cat > "$FB/sudo" <<'EOF'
#!/bin/bash
if [ "$1" = -n ]; then shift; [ "${FAKE_SUDO_NOPASS:-0}" = 1 ] || { echo "sudo: a password is required" >&2; exit 1; }; fi
echo "sudo $*" >> "$FAKE_LOG"; exec "$@"
EOF
printf '#!/bin/bash\n[ -n "${FAKE_RUNNING:-}" ] && [ "${@: -1}" = "$FAKE_RUNNING" ] && echo 4242\n' > "$FB/pgrep"
printf '#!/bin/bash\necho "pkill $*" >> "$FAKE_LOG"\n' > "$FB/pkill"
chmod +x "$FB"/*
export FAKE_PKGDB=$FDB FAKE_LOG=$FLOG
pv() { sed -n "s/^$2=//p" "$U/clone/modules/desktop/apps/$1/pkgbuild/PKGBUILD"; }
CHAT=$(pv jarvis-chat pkgver); SW="$(pv switcher pkgver)-$(pv switcher pkgrel)"
printf 'jarvis-chat 0.0.1-1\nswitcher %s\n' "$SW" > "$FDB"   # an old Jarvis Chat, a current switcher, no swipes
(cd "$U/clone" && HOME=$HD ./install.sh --modules core,desktop --yes --no-systemd --no-plugins --name Sam > "$T/desk-install.log" 2>&1)
echo '# chat change' >> "$U/src/modules/desktop/apps/jarvis-chat/README.md"
git -C "$U/src" -c user.name=t -c user.email=t@t commit -qam "chat sync" && git -C "$U/src" push -q "$U/origin.git" main
dk() { HOME=$HD PATH="$FB:$PATH" JARVIS_KIT_APPS_TEST=1 JARVIS_NOTIFY_DRYRUN=1 "$@"; }
dk env FAKE_RUNNING=jarvis-chat "$HD/.local/bin/jarvis-kit" update > "$T/desk-upd.log" 2>&1; rc=$?
AS=$HD/.local/share/jarvis-kit/apps; INBOX=$HD/.local/state/jarvis/inbox.jsonl
check "update exits 0 (no passwordless sudo)" "[ $rc = 0 ]"
check "it built the old app only, without asking for a password" "[ \"\$(grep -c '^makepkg' '$FLOG')\" = 1 ] && grep -q '^makepkg jarvis-chat' '$FLOG' && ! grep -q '^sudo' '$FLOG'"
check "not installed: the package waits, the notification says how" "grep -q '^jarvis-chat 0.0.1-1' '$FDB' && [ -s '$AS/jarvis-chat.pending' ] && grep -q \"Jarvis Chat $CHAT is ready — run jarvis-kit apps\" '$INBOX'"
check "a current app is only remembered, a missing one ignored" "[ -s '$AS/switcher.built' ] && [ ! -e '$AS/swipes.built' ]"
check "the update report lists it" "grep -q 'Desktop apps' '$HD/.local/share/jarvis-kit/last-update.md' && grep -q 'is ready' '$HD/.local/share/jarvis-kit/last-update.md'"
dk env FAKE_RUNNING=jarvis-chat "$HD/.local/bin/jarvis-kit" doctor > "$T/desk-doctor.log" 2>&1
check "doctor: Update ready line with the fix" "grep -q \"Update ready: Jarvis Chat $CHAT (you have 0.0.1)\" '$T/desk-doctor.log' && grep -q 'run jarvis-kit apps' '$T/desk-doctor.log'"
dk env FAKE_RUNNING=jarvis-chat "$HD/.local/bin/jarvis-kit" apps > "$T/desk-apps.log" 2>&1; rc=$?
check "jarvis-kit apps installs the waiting package (sudo, no rebuild)" "[ $rc = 0 ] && grep -q \"^jarvis-chat $CHAT-\" '$FDB' && grep -q '^sudo pacman -U' '$FLOG' && [ \"\$(grep -c '^makepkg' '$FLOG')\" = 1 ] && [ ! -e '$AS/jarvis-chat.pending' ]"
check "an open app isn't stopped; you're told to reopen it" "! grep -q pkill '$FLOG' && grep -q 'close it and open it again' '$T/desk-apps.log'"
dk "$HD/.local/bin/jarvis-kit" doctor > "$T/desk-doctor2.log" 2>&1
check "doctor: no update waiting now" "! grep -q 'Update ready' '$T/desk-doctor2.log' && grep -q \"Jarvis Chat $CHAT\" '$T/desk-doctor2.log'"
echo '# switcher fix, same version' >> "$U/src/modules/desktop/apps/switcher/README.md"
git -C "$U/src" -c user.name=t -c user.email=t@t commit -qam "switcher fix" && git -C "$U/src" push -q "$U/origin.git" main
: > "$FLOG"; dk env FAKE_SUDO_NOPASS=1 FAKE_RUNNING=switcher "$HD/.local/bin/jarvis-kit" update > "$T/desk-upd2.log" 2>&1; rc=$?
check "passwordless sudo: a changed source (same version) is rebuilt and installed during the update" "[ $rc = 0 ] && grep -q '^makepkg switcher' '$FLOG' && grep -q '^sudo pacman -U --noconfirm .*switcher-' '$FLOG' && ! grep -q '^makepkg jarvis-chat' '$FLOG' && [ ! -e '$AS/switcher.pending' ]"
check "running switcher left alone, told it switches over at next login" "! grep -q pkill '$FLOG' && grep -q 'Alt+Tab switcher .* is installed. It.s open now, so it switches over when you next log in' '$INBOX'"
sed -i 's/^jarvis-chat .*/jarvis-chat 99.0-1/' "$FDB"; : > "$FLOG"
dk "$HD/.local/bin/jarvis-kit" apps > "$T/desk-apps2.log" 2>&1
check "a newer app than the kit's is never downgraded" "! grep -q makepkg '$FLOG' && grep -q 'Jarvis Chat 99.0 is up to date' '$T/desk-apps2.log'"
unset FAKE_PKGDB FAKE_LOG

echo
echo "logs: $T"
echo "RESULT: $pass passed, $failn failed"
[ $failn = 0 ]
