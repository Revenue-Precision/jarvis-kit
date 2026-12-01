# shellcheck shell=bash
# Customisation on a pretend Mac (sourced by tests/mac.sh at its end: check, KIT, T, FAKE, FAKE_STATE are set).
# render keeps your edits, updates deliver kit changes to settings files you never edited, say never goes silent over a
# voice name, focus reads its list line by line and its length and music from the settings, your own instant voice
# commands (fast.d), and doctor checks the Mac voice.
HC=$T/home-cust; rm -rf "$HC"; mkdir -p "$HC"
MC() { env HOME="$HC" JARVIS_OS_OVERRIDE=Darwin PATH="$FAKE:$PATH" JARVIS_HS="$FAKE/hs" "$@"; }
MC "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/cust-install.log" 2>&1
check "customisation: a fresh pretend-Mac install for these checks" "[ -x '$HC/.local/bin/jarvis-kit' ] && [ -f '$HC/.config/jarvis/persona.md' ]"

# ---- render keeps what you wrote
echo '- Call me Captain.' >> "$HC/.config/jarvis/persona.md"
sed -i 's/^JARVIS_USER_NAME=.*/JARVIS_USER_NAME="Robin"/' "$HC/.config/jarvis/kit.env"
MC "$HC/.local/bin/jarvis-kit" render > "$T/cust-render.log" 2>&1
check "render on a Mac: your persona.md keeps your line; the kit's version with the new name is next to it" "grep -q 'Call me Captain' '$HC/.config/jarvis/persona.md' && grep -q \"Robin's personal assistant on this Mac\" '$HC/.config/jarvis/persona.md.kit-new' && grep -q 'has your own edits' '$T/cust-render.log'"
check "...files you never edited follow the new name (shortcuts.md, names.md)" "grep -q Robin '$HC/.config/voice-command/shortcuts.md' && grep -q Robin '$HC/.config/jarvis/names.md'"
MC "$HC/.local/bin/jarvis-kit" take persona.md > /dev/null 2>&1
check "take persona.md gives the kit's version back, filled in" "grep -q \"Robin's personal assistant on this Mac\" '$HC/.config/jarvis/persona.md' && [ ! -e '$HC/.config/jarvis/persona.md.kit-new' ]"
sed -i 's/^JARVIS_USER_NAME=.*/JARVIS_USER_NAME="Sam"/' "$HC/.config/jarvis/kit.env"; MC "$HC/.local/bin/jarvis-kit" render > /dev/null 2>&1

# ---- say: a voice name the Mac doesn't have falls back to the default voice, and says so in the log
cat > "$T/sys-say" <<'EOF'
#!/bin/bash
if [ "$1" = -v ] && [ "$2" = '?' ]; then printf '%s\n' 'Daniel              en_GB    # Hello! My name is Daniel.' 'Bad News            en_US    # The light you see at the end of the tunnel.' 'Samantha            en_US    # Hello! My name is Samantha.'; exit 0; fi
[ "$1" = -v ] && [ "$2" != Daniel ] && [ "$2" != 'Bad News' ] && [ "$2" != Samantha ] && { echo "Voice \`$2' not found." >&2; exit 1; }
cat >/dev/null; echo "say $*" >> "$FAKE_STATE/syssay.log"
EOF
chmod +x "$T/sys-say"; : > "$FAKE_STATE/syssay.log"
printf 'JARVIS_MAC_VOICE="Danial"\n' >> "$HC/.config/jarvis/kit.env"
MC env JARVIS_MAC_SAY="$T/sys-say" "$HC/.local/bin/say" "Hello there" >/dev/null 2>&1
check "say: a misspelt JARVIS_MAC_VOICE speaks with the default voice instead of going silent" "grep -qx 'say -f -' '$FAKE_STATE/syssay.log'"
check "...and the log says which name it didn't find, and how to pick another" "grep -q 'the Mac voice \"Danial\" isn.t on this Mac' '$HC/.local/state/jarvis/logs/say.log' && grep -q 'jarvis-mac setting set voice' '$HC/.local/state/jarvis/logs/say.log'"
mkdir -p "$HC/.config/say"; echo "Bad News" > "$HC/.config/say/mac-voice"; : > "$FAKE_STATE/syssay.log"
MC env JARVIS_MAC_SAY="$T/sys-say" "$HC/.local/bin/say" "Hello there" >/dev/null 2>&1
check "say: the voice chosen with jarvis-mac setting set voice wins over kit.env (a name with a space too)" "grep -qx 'say -v Bad News -f -' '$FAKE_STATE/syssay.log'"
rm -f "$HC/.config/say/mac-voice"
MC env JARVIS_MAC_SAY="$T/sys-say" "$HC/.local/bin/jarvis-kit" doctor > "$T/cust-doctor.log" 2>&1
check "doctor: a Mac voice this Mac doesn't have is a fix, with how" "grep -q 'the Mac voice \"Danial\" is on this Mac: choose one it has: jarvis-mac setting set voice' '$T/cust-doctor.log'"
sed -i '/^JARVIS_MAC_VOICE=/d' "$HC/.config/jarvis/kit.env"
echo Daniel > "$HC/.config/say/mac-voice"
MC env JARVIS_MAC_SAY="$T/sys-say" "$HC/.local/bin/jarvis-kit" doctor > "$T/cust-doctor2.log" 2>&1
check "...and one it has passes" "grep -q '✓ the Mac voice \"Daniel\" is on this Mac' '$T/cust-doctor2.log'"
rm -f "$HC/.config/say/mac-voice"

# ---- focus: each line of focus-distractions on its own; a bad pattern is skipped and named; length and music settings
cp "$HC/.local/bin/jarvis-mac" "$T/jarvis-mac.real"
cat > "$HC/.local/bin/jarvis-mac" <<'EOF'
#!/bin/bash
echo "$*" >> "${FAKE_STATE:?}/focus-mac.log"
case "$1 ${2:-}" in
  "apps --json") echo '[{"name":"Slack","hidden":false},{"name":"Discord","hidden":false},{"name":"Telegram","hidden":false},{"name":"Mail","hidden":false},{"name":"Mailspring","hidden":false},{"name":"Notes","hidden":false}]' ;;
  "dnd status") echo off ;;
esac
exit 0
EOF
printf '#!/bin/bash\necho "yt $*" >> "${FAKE_STATE:?}/focus-yt.log"\n' > "$HC/.local/bin/jarvis-yt"
chmod +x "$HC/.local/bin/jarvis-mac" "$HC/.local/bin/jarvis-yt"
printf '%s\n' '# my list' 'Slack  ' 're:Discord (beta' 're:^tele' 'mail' > "$HC/.config/jarvis/focus-distractions"
: > "$FAKE_STATE/focus-mac.log"; : > "$FAKE_STATE/focus-yt.log"
out=$(MC "$HC/.local/bin/jarvis-focus" start 2>&1)
hid=$(sed -n 's/^hide //p' "$FAKE_STATE/focus-mac.log" | sort | tr '\n' ',')
check "focus: a plain line is an app's name (any case, spaces trimmed), re: is a pattern (hid: $hid)" "[ '$hid' = 'Mail,Slack,Telegram,' ]"
check "...a pattern that can't be read is skipped and named, the rest still work" "grep -q \"Skipped a line in focus-distractions I couldn't read: re:Discord (beta\" <<<\"\$out\" && grep -q '3 distractions hidden' <<<\"\$out\""
check "...with no setting it is 60 minutes of lo-fi" "grep -q '60 minutes' <<<\"\$out\" && grep -q 'yt bg lofi hip hop beats to focus' '$FAKE_STATE/focus-yt.log'"
MC "$HC/.local/bin/jarvis-focus" stop > /dev/null 2>&1
printf '{"focus.minutes": 45, "focus.music": "off"}\n' > "$HC/.config/jarvis/mac-settings.json"; : > "$FAKE_STATE/focus-yt.log"
out=$(MC "$HC/.local/bin/jarvis-focus" start 2>&1)
check "focus: jarvis-mac setting focus.minutes 45 and focus.music off are used" "grep -q '45 minutes' <<<\"\$out\" && ! grep -q 'yt bg' '$FAKE_STATE/focus-yt.log'"
MC "$HC/.local/bin/jarvis-focus" stop > /dev/null 2>&1
out=$(MC "$HC/.local/bin/jarvis-focus" start 20 2>&1)
check "...a length you say still wins" "grep -q '20 minutes' <<<\"\$out\""
MC "$HC/.local/bin/jarvis-focus" stop > /dev/null 2>&1
rm -f "$HC/.config/jarvis/mac-settings.json"; cp "$T/jarvis-mac.real" "$HC/.local/bin/jarvis-mac"

# ---- your own instant voice commands: ~/.config/voice-command/fast.d/*.tsv, read before fast.tsv
mkdir -p "$HC/.config/voice-command/fast.d"
printf '^test ping$\techo pong > %s\tPong.' "$T/fast-ping" > "$HC/.config/voice-command/fast.d/mine.tsv"   # no newline at the end
printf '^next song$\techo mine > %s\tMine.\n' "$T/fast-next" > "$HC/.config/voice-command/fast.d/override.tsv"
: > "$FAKE_STATE/claude.log"
MC "$HC/.local/bin/jarvis-ask" "Jarvis test ping" > /dev/null 2>&1; sleep 1.5
check "an instant command of your own (fast.d) runs with no Claude call" "[ \"\$(cat '$T/fast-ping' 2>/dev/null)\" = pong ] && ! grep -q ARGS '$FAKE_STATE/claude.log'"
MC "$HC/.local/bin/jarvis-ask" "next song" > /dev/null 2>&1; sleep 1.5
check "...and yours win over the kit's own (fast.tsv)" "[ \"\$(cat '$T/fast-next' 2>/dev/null)\" = mine ]"
rm -rf "$HC/.config/voice-command/fast.d"

# ---- updates: a settings file you never edited gets the kit's change (backed up); one you edited gets <file>.kit-new
CU=$T/cust-upd; rm -rf "$CU"; mkdir -p "$CU/src" "$CU/home"
(cd "$KIT" && tar --exclude=.git -cf - .) | tar -C "$CU/src" -xf -
git -C "$CU/src" init -q -b main && git -C "$CU/src" add -A && git -C "$CU/src" -c user.name=t -c user.email=t@example.com commit -qm base
git clone -q --bare "$CU/src" "$CU/origin.git" && git clone -q "$CU/origin.git" "$CU/clone"
(cd "$CU/clone" && env HOME="$CU/home" JARVIS_OS_OVERRIDE=Darwin PATH="$FAKE:$PATH" ./install.sh --yes --no-setup-voice --name Sam > "$T/cust-upd-install.log" 2>&1)
CH=$CU/home/.config
echo 'Zoom' >> "$CH/jarvis/focus-distractions"                                                     # you edited this one
echo '- Zorblax: my cat' >> "$CH/jarvis/names.md"                                                 # and this one, which the kit doesn't change
printf '^kit test line$\ttrue\tKit.\n' >> "$CU/src/modules/mac/home/.config/voice-command/fast.tsv"    # the kit changes three
printf '^kit test line$\ttrue\tKit.\n' >> "$CU/src/modules/core/home/.config/voice-command/fast.tsv"   # (and Linux's)
echo 'Kit new app' >> "$CU/src/modules/mac/home/.config/jarvis/focus-distractions"
sed -i 's/^-- After a change:/-- (kit change) After a change:/' "$CU/src/modules/mac/home/.config/jarvis/mac.lua"
git -C "$CU/src" -c user.name=t -c user.email=t@example.com commit -qam "kit settings change" && git -C "$CU/src" push -q "$CU/origin.git" main
env HOME="$CU/home" JARVIS_OS_OVERRIDE=Darwin PATH="$FAKE:$PATH" "$CU/home/.local/bin/jarvis-kit" update > "$T/cust-upd.log" 2>&1; rc=$?
check "update on a Mac exits 0" "[ $rc = 0 ]"
check "...a settings file you never edited gets the kit's change (fast.tsv, mac.lua)" "grep -q 'kit test line' '$CH/voice-command/fast.tsv' && grep -q '(kit change) After a change' '$CH/jarvis/mac.lua'"
check "...and the old copy is backed up first" "find '$CU/home/.local/share/jarvis-kit/backups' -name fast.tsv | grep -q ."
check "...one you edited keeps your lines; the kit's version is next to it as .kit-new" "grep -qx Zoom '$CH/jarvis/focus-distractions' && ! grep -q 'Kit new app' '$CH/jarvis/focus-distractions' && grep -q 'Kit new app' '$CH/jarvis/focus-distractions.kit-new' && ! grep -qx Zoom '$CH/jarvis/focus-distractions.kit-new'"
check "...one you edited that the kit didn't change gets no .kit-new" "grep -q Zorblax '$CH/jarvis/names.md' && [ ! -e '$CH/jarvis/names.md.kit-new' ]"
check "...and the update's report and summary say so in one line each" "grep -q 'focus-distractions.kit-new' '$CU/home/.local/share/jarvis-kit/last-update.md' && grep -q \"the kit's version of 1 settings file(s) is next to yours as .kit-new\" '$T/cust-upd.log'"
check "...the replaced files count as the kit's again (next update replaces them too)" "grep -qF \"\$(sha256sum '$CH/voice-command/fast.tsv')\" '$CU/home/.local/share/jarvis-kit/installed.sha256'"
# the same update on Linux leaves settings files alone, as before
HL2=$CU/home-linux; mkdir -p "$HL2"
git -C "$CU/clone" reset -q --hard HEAD~1
(cd "$CU/clone" && env HOME="$HL2" ./install.sh --yes --no-systemd --no-plugins --no-setup-voice --modules core --name Sam > "$T/cust-linux.log" 2>&1)
env HOME="$HL2" "$HL2/.local/bin/jarvis-kit" update > "$T/cust-linux-upd.log" 2>&1
check "on Linux an update still keeps every settings file as it was (Mac-only change)" "! grep -q 'kit test line' '$HL2/.config/voice-command/fast.tsv' 2>/dev/null && [ -z \"\$(find '$HL2/.config' -name '*.kit-new')\" ]"
