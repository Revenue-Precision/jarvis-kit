# shellcheck shell=bash
# Sourced by tests/mac.sh (section 12): Jarvis Chat after a kit update on a Mac. An update rebuilds the app you have
# when the update changed it (install.sh runs jarvis-kit apps --auto) and says what came of it, in a notification and
# in the update's report. Before, a Mac's update never rebuilt the app, and a rebuild that failed ended without a
# word, so the kit moved on and the app stayed old with nothing to say so. On a pretend Mac, with stand-ins for
# Homebrew, the Mac build and pgrep.
KA=$T/kit-apps; HA=$T/home-apps; FA=$T/fake-apps; mkdir -p "$KA" "$HA" "$FA/qt/bin"
(cd "$KIT" && tar --exclude=.git --exclude='*/build' --exclude=__pycache__ --exclude=./.claude -cf - .) | tar -C "$KA" -xf -
AC=$KA/modules/desktop/apps/jarvis-chat
cat > "$AC/bin/build-mac" <<'BUILD'
#!/bin/sh
# stand-in for the Mac build: an app that says which build it is, or an error
echo build >> "$FAKE_STATE/chat-builds"
[ -f "$FAKE_STATE/chat-build-fails" ] && { echo "Project ERROR: Unknown module(s) in QT: quick" >&2; exit 1; }
rm -rf "build/mac/Jarvis Chat.app"; mkdir -p "build/mac/Jarvis Chat.app/Contents/MacOS"
wc -l < "$FAKE_STATE/chat-builds" | tr -d ' ' > "build/mac/Jarvis Chat.app/Contents/MacOS/build-number"
BUILD
chmod +x "$AC/bin/build-mac"
git -C "$KA" init -q >/dev/null 2>&1; git -C "$KA" add -A >/dev/null 2>&1; git -C "$KA" -c user.name=t -c user.email=t@t commit -qm "the kit" >/dev/null 2>&1
printf '#!/bin/sh\nexit 0\n' > "$FA/qt/bin/qmake"
cat > "$FA/brew" <<BREW
#!/bin/sh
[ "\$1 \$2" = "--prefix qt" ] && { [ -f "\$FAKE_STATE/no-qt" ] && exit 1; echo "$FA/qt"; exit 0; }
exit 0
BREW
cat > "$FA/pgrep" <<'PGREP'
#!/bin/sh
[ "$1 $2" = "-x jarvis-chat" ] && { [ -f "$FAKE_STATE/chat-open" ]; exit $?; }
exec /usr/bin/pgrep "$@"
PGREP
chmod +x "$FA/qt/bin/qmake" "$FA/brew" "$FA/pgrep"
rm -f "$FAKE_STATE"/chat-builds "$FAKE_STATE"/chat-build-fails "$FAKE_STATE"/chat-open "$FAKE_STATE"/no-qt; : > "$T/apps-keep"
AK() { env HOME="$HA" JARVIS_OS_OVERRIDE=Darwin PATH="$FA:$FAKE:$PATH" JARVIS_HS="$FAKE/hs" FAKE_STATE="$FAKE_STATE" JARVIS_KIT_APPS_TEST=1 JARVIS_NOTIFY_DRYRUN=1 "$@"; }
AUPD() { AK env JARVIS_KIT_KEEP="$T/apps-keep" "$KA/install.sh" --yes --no-systemd --no-plugins --no-live-background --no-setup-voice > "$1" 2>&1; }   # as `jarvis-kit update` runs it
abuilds() { wc -l < "$FAKE_STATE/chat-builds" 2>/dev/null | tr -d ' '; }
atree() { git -C "$KA" rev-parse "HEAD:modules/desktop/apps/jarvis-chat"; }
atold() { jq -r 'select(.source == "jarvis-kit") | .title + ": " + .message' "$AIN" 2>/dev/null; }
achange() { echo "// $1" >> "$AC/src/main.cpp"; git -C "$KA" -c user.name=t -c user.email=t@t commit -qam "$1" >/dev/null 2>&1; }
AK "$KA/install.sh" --yes --no-setup-voice --name Sam > "$T/apps-install.log" 2>&1
ASA=$HA/.local/share/jarvis-kit/apps; AIN=$HA/.local/state/jarvis/inbox.jsonl; APP="$HA/Applications/Jarvis Chat.app"

AUPD "$T/apps-upd0.log"; rc=$?
check "a Mac without Jarvis Chat: an update builds nothing and says nothing about it" "[ $rc = 0 ] && [ ! -e '$FAKE_STATE/chat-builds' ] && [ ! -s '$ASA/last-run.md' ] && ! atold | grep -q 'Jarvis Chat'"

mkdir -p "$APP/Contents/MacOS"; echo old > "$APP/Contents/MacOS/build-number"   # the app you built a while ago
AUPD "$T/apps-upd1.log"; rc=$?
check "a Mac with Jarvis Chat: the update rebuilds it and puts the new one in place" "[ $rc = 0 ] && [ \"\$(abuilds)\" = 1 ] && [ \"\$(cat '$APP/Contents/MacOS/build-number')\" = 1 ] && [ ! -e '$APP.new' ] && [ \"\$(cat '$ASA/jarvis-chat.built')\" = \"\$(atree)\" ]"
check "...moved there, not copied: no second Jarvis Chat is left in the build folder for Spotlight to find" "[ ! -e '$AC/build/mac/Jarvis Chat.app' ] && [ -d '$APP' ]"
check "...and tells you, in a notification and in the update's report" "atold | grep -qx 'Jarvis Chat updated: The new Jarvis Chat is installed.' && grep -qx -- '- The new Jarvis Chat is installed.' '$ASA/last-run.md'"
AUPD "$T/apps-upd2.log"
mkdir -p "$AC/build/mac/Jarvis Chat.app"; AUPD "$T/apps-upd-left.log"   # an older kit left its build copy behind
check "an update removes a copy an older kit left in the build folder, without building" "[ ! -e '$AC/build/mac/Jarvis Chat.app' ] && [ \"\$(abuilds)\" = 1 ] && [ -d '$APP' ]"
check "an update that didn't change the app builds nothing more and tells nothing more" "[ \"\$(abuilds)\" = 1 ] && [ \"\$(atold | grep -c 'Jarvis Chat')\" = 1 ] && [ ! -s '$ASA/last-run.md' ]"

achange "a change to the app"; touch "$FAKE_STATE/chat-build-fails"; WAS=$(cat "$ASA/jarvis-chat.built")
AUPD "$T/apps-upd3.log"; rc=$?
check "the rebuild fails: the update still finishes, and the app you have is left as it was" "[ $rc = 0 ] && [ \"\$(abuilds)\" = 2 ] && [ \"\$(cat '$APP/Contents/MacOS/build-number')\" = 1 ] && [ \"\$(cat '$ASA/jarvis-chat.built')\" = '$WAS' ] && [ '$WAS' != \"\$(atree)\" ]"
check "...and it says so plainly: the app is still the old one, where the log is, how to try again" "atold | grep -q \"^Jarvis Chat didn't build: This update has changes for Jarvis Chat, but the app wasn't rebuilt, so the one you have is still the old one: it didn't build. The log is $ASA/build.log; paste it into a Jarvis chat to get it fixed, or try again with: jarvis apps\$\" && grep -q -- \"^- This update has changes for Jarvis Chat.*it didn't build\" '$ASA/last-run.md' && grep -q \"Jarvis Chat didn't build\" '$T/apps-upd3.log'"
check "...with the build's own words in the log" "grep -q 'Unknown module(s) in QT: quick' '$ASA/build.log' && grep -q 'jarvis-kit apps --auto' '$ASA/build.log'"

rm -f "$FAKE_STATE/chat-build-fails"; touch "$FAKE_STATE/chat-open"
AUPD "$T/apps-upd4.log"
check "the next update tries again; an app that's open is told to be closed and opened again" "[ \"\$(abuilds)\" = 3 ] && [ \"\$(cat '$APP/Contents/MacOS/build-number')\" = 3 ] && [ \"\$(cat '$ASA/jarvis-chat.built')\" = \"\$(atree)\" ] && atold | grep -qx \"Jarvis Chat updated: The new Jarvis Chat is installed. It's open now: close it and open it again to get the new version.\""
rm -f "$FAKE_STATE/chat-open"

achange "another change"; touch "$FAKE_STATE/no-qt"
AUPD "$T/apps-upd5.log"; rc=$?
check "no Qt to build with: nothing is installed behind your back, and you're told the app is the old one" "[ $rc = 0 ] && [ \"\$(abuilds)\" = 3 ] && atold | grep -q \"^Jarvis Chat not updated: This update has changes for Jarvis Chat.*Homebrew's Qt isn't installed. Run: jarvis apps\$\""
rm -f "$FAKE_STATE/no-qt"

N=$(atold | wc -l); touch "$FAKE_STATE/chat-build-fails"
AK "$KA/bin/jarvis-kit" apps > "$T/apps-hand1.log" 2>&1; rc=$?
check "by hand (jarvis apps): a failed build is an error with the log's place, and no notification (you're looking at it)" "[ $rc != 0 ] && grep -q \"Jarvis Chat didn't build (log: $ASA/build.log)\" '$T/apps-hand1.log' && [ \"\$(atold | wc -l)\" = '$N' ] && [ \"\$(cat '$APP/Contents/MacOS/build-number')\" = 3 ]"
rm -f "$FAKE_STATE/chat-build-fails"
AK "$KA/bin/jarvis-kit" apps > "$T/apps-hand2.log" 2>&1; rc=$?
check "by hand, building: the new app is in place" "[ $rc = 0 ] && grep -q 'Jarvis Chat is in $HA/Applications' '$T/apps-hand2.log' && [ \"\$(cat '$APP/Contents/MacOS/build-number')\" = 5 ] && [ \"\$(cat '$ASA/jarvis-chat.built')\" = \"\$(atree)\" ] && [ \"\$(atold | wc -l)\" = '$N' ]"
AK "$KA/bin/jarvis-kit" apps > "$T/apps-hand3.log" 2>&1
check "by hand again: up to date, nothing built" "grep -q 'Jarvis Chat is up to date' '$T/apps-hand3.log' && [ \"\$(abuilds)\" = 5 ]"
