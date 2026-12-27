# shellcheck shell=bash
# tests/reply.sh (sourced by tests/run.sh): jarvis-reply discord with files, against stand-ins for the Discord window
# (hyprctl), the keyboard (wtype), the clipboard (wl-copy/wl-paste), screenshots (grim), OCR (tesseract) and Claude.
# Nothing here touches a real window or sends anything: every key press only lands in a log.
RP=$T/reply; RH=$RP/home; RF=$RP/fake; mkdir -p "$RH/.local/bin" "$RF" "$RP/files"
JR="$KIT/modules/work/home/.local/bin/jarvis-reply"
cat > "$RF/hyprctl" <<'EOF'
#!/usr/bin/env bash
case "$1" in
  clients) cat "$RF/clients.json" ;;
  activewindow) printf '{"address":"%s"}\n' "$(cat "$RF/active")" ;;
  dispatch) echo "dispatch $*" >> "$RF/keys.log"; a=$(grep -o 'address:0x[0-9a-f]*' <<<"$*" | head -1); [ -n "$a" ] && echo "${a#address:}" > "$RF/active" ;;
esac
EOF
printf '#!/bin/sh\necho "wtype $*" >> "$RF/keys.log"\n' > "$RF/wtype"
printf '#!/bin/sh\necho "wl-copy $*" >> "$RF/keys.log"; cat >> "$RF/clip.log"; echo >> "$RF/clip.log"\n' > "$RF/wl-copy"
printf '#!/bin/sh\ncase "$1" in -l) echo "text/plain;charset=utf-8" ;; -n) printf OLDCLIP ;; esac\n' > "$RF/wl-paste"
printf '#!/bin/sh\nfor a; do last=$a; done; : > "$last"\n' > "$RF/grim"
# what can be read in the chat ($RF/ocr) and, separately, in the message box ($RF/ocr-box)
printf '#!/bin/sh\ncase "$1" in *-box.png) cat "$RF/ocr-box" 2>/dev/null ;; *) cat "$RF/ocr" ;; esac\n' > "$RF/tesseract"
printf '#!/bin/sh\nexit 0\n' > "$RF/magick"; cp "$RF/magick" "$RF/sleep"
printf '#!/bin/sh\necho "notify $*" >> "$RF/keys.log"\n' > "$RF/notify-send"
cat > "$RH/.local/bin/jarvis-claude" <<'EOF'
#!/bin/sh
# the chat header the stand-in "sees": $RF/chat if set, else @Sam
c=$(cat "$RF/chat" 2>/dev/null || echo @Sam)
jq -nc --arg c "$c" '{chat: $c, last: "hi", reply: "here you go", spoken: "they said hi"}'
EOF
printf '#!/bin/sh\nexit 0\n' > "$RH/.local/bin/jarvis-log"
chmod +x "$RF"/* "$RH/.local/bin"/*
rp_window() {   # rp_window "<title>": one Discord window, focused elsewhere to start with
  printf '[{"class":"chrome-discord.com__channels_@me-Default","title":"%s","address":"0xd15c","at":[0,0],"size":[1200,800]}]\n' "$1" > "$RF/clients.json"
  echo 0xother > "$RF/active"; : > "$RF/keys.log"; : > "$RF/clip.log"; rm -f "$RH/.local/state/jarvis/reply-pending.json"
}
JRUN() { env HOME="$RH" RF="$RF" PATH="$RF:$PATH" "$JR" "$@"; }
printf 'zip one\n' > "$RP/files/a.zip"; printf 'two\n' > "$RP/files/b file.zip"
truncate -s 11M "$RP/files/big.zip"
A=$RP/files/a.zip; B="$RP/files/b file.zip"

rp_window "(2) Discord | @Sam"
JRUN discord >/dev/null; check "no person: usage, exit 2" "[ $? = 2 ]"
JRUN discord Sam "hi" --bogus >/dev/null; check "an unknown option is refused (exit 2)" "[ $? = 2 ]"
JRUN discord Sam "hi" --file >/dev/null; check "--file without a path is refused (exit 2)" "[ $? = 2 ]"
JRUN discord Sam hi there >/dev/null; check "an unquoted message (three words) is refused, not half-sent (exit 2)" "[ $? = 2 ]"
check "...and none of that touched the keyboard or the window" "[ ! -s '$RF/keys.log' ]"

out=$(JRUN discord Sam "the zips" --file "$RP/files/nope.zip" 2>&1); rc=$?
check "a missing file: exit 1, says which, types nothing" "[ $rc = 1 ] && grep -q 'No such file: .*nope.zip' <<<\"\$out\" && [ ! -s '$RF/keys.log' ]"
out=$(JRUN discord Sam "the zips" --file "$A" --file "$RP/files/big.zip" 2>&1); rc=$?
check "a file over 10 MB is refused before anything is opened, with its size and the limit" "[ $rc = 1 ] && grep -q 'Too big for Discord: big.zip is 11.0 MB; the upload limit is 10 MB' <<<\"\$out\" && [ ! -s '$RF/keys.log' ]"
out=$(JARVIS_DISCORD_UPLOAD_MB=20 JRUN discord Sam "the zips" --file "$RP/files/big.zip" --dry-run 2>&1); rc=$?
check "...a higher limit (JARVIS_DISCORD_UPLOAD_MB, for Nitro) lets it through" "[ $rc = 0 ] && grep -q 'big.zip (11.0 MB)' <<<\"\$out\""
eleven=(); for i in $(seq 1 11); do eleven+=(--file "$A"); done
out=$(JRUN discord Sam "x" "${eleven[@]}" 2>&1); rc=$?
check "more than 10 files is refused (Discord's own limit)" "[ $rc = 1 ] && grep -q 'at most 10 files' <<<\"\$out\""

out=$(JRUN discord Sam "the zips" --file "$A" --file="$B" --dry-run 2>&1); rc=$?
check "--dry-run says who, what and which files with sizes, and that nothing was sent" "[ $rc = 0 ] && grep -q 'Would open the Discord chat with \"Sam\"' <<<\"\$out\" && grep -q 'a.zip (1 KB), b file.zip (1 KB)' <<<\"\$out\" && grep -q 'Nothing was sent (dry run)' <<<\"\$out\""
check "...and it touched no key, window or clipboard" "[ ! -s '$RF/keys.log' ] && [ ! -s '$RF/clip.log' ]"
out=$(JRUN discord Sam "" --file "$A" --dry-run 2>&1)
check "with files the text may be empty (a short 'here they are')" "grep -q 'write in your style: \"here are the files\"' <<<\"\$out\""

# a real run, against the stand-ins: OCR can read both names in the message box
rp_window "(2) Discord | @Sam"; printf 'here you go\na.zip 1 KB   b file.zip 1 KB\n' > "$RF/ocr"
out=$(JRUN discord Sam "the zips" --file "$A" --file "$B" 2>&1); rc=$?
check "files attached and seen: it sends and says what went, with the files" "[ $rc = 0 ] && grep -q 'Sent to Sam: \"here you go\" with a.zip (1 KB), b file.zip (1 KB)\\.' <<<\"\$out\""
check "...the files went onto the clipboard as file links (spaces encoded)" "grep -q 'wl-copy -t text/uri-list' '$RF/keys.log' && grep -qF 'file://$RP/files/a.zip' '$RF/clip.log' && grep -qF 'file://$RP/files/b%20file.zip' '$RF/clip.log'"
check "...pasted (Ctrl+V), then the text typed, then Enter, in that order" "awk '/wtype -M ctrl v -m ctrl/{p=NR} /wtype -- here you go/{t=NR} END{exit !(p && t && p<t)}' '$RF/keys.log' && tail -n 3 '$RF/keys.log' | grep -q 'wtype -k Return'"
check "...and the clipboard's own text was put back" "grep -qx 'OLDCLIP' '$RF/clip.log'"

rp_window "(2) Discord | @Sam"; printf 'Message @Sam\nnothing attached here\n' > "$RF/ocr"
out=$(JRUN discord Sam "the zips" --file "$A" 2>&1); rc=$?
check "files that don't show up in the message box: nothing sent, said plainly (exit 1)" "[ $rc = 1 ] && grep -q \"Nothing sent: the files didn't show up\" <<<\"\$out\" && ! grep -q 'wtype -- here you go' '$RF/keys.log'"

rp_window "(2) Discord | @Other"; printf 'a.zip\n' > "$RF/ocr"
out=$(JRUN discord Sam "the zips" --file "$A" 2>&1); rc=$?
check "with files, a window title naming someone else stops it before anything is pasted" "[ $rc = 1 ] && grep -q 'Discord opened @Other, not Sam' <<<\"\$out\" && ! grep -q 'ctrl v' '$RF/keys.log' && ! grep -q 'wtype -- here you go' '$RF/keys.log'"

rp_window "@Sam - Discord"; printf 'Sam\nhere you go\n' > "$RF/ocr"; printf 'Message @Sam\n' > "$RF/ocr-box"
out=$(JRUN discord Sam "hi there" 2>&1); rc=$?
check "text only still works as before (no clipboard, no OCR; the app's title form is fine)" "[ $rc = 0 ] && grep -q 'Sent to Sam: \"here you go\"' <<<\"\$out\" && ! grep -q wl-copy '$RF/keys.log' && grep -q 'wtype -- here you go' '$RF/keys.log'"

# Enter was pressed, but did it arrive? It says "Sent" only when the message can be read in the chat
rp_window "@Sam - Discord"; printf 'Sam\nan older message\n' > "$RF/ocr"
out=$(JRUN discord Sam "hi there" 2>&1); rc=$?
check "a message that isn't in the chat afterwards is never called sent (exit 1), and it isn't typed twice" "[ $rc = 1 ] && ! grep -q '^Sent' <<<\"\$out\" && grep -q \"can't see it in the chat\" <<<\"\$out\" && [ \"\$(grep -c 'wtype -- here you go' '$RF/keys.log')\" = 1 ]"
rp_window "@Sam - Discord"; printf 'Sam\nhere you go\n' > "$RF/ocr"; printf 'here you go\n' > "$RF/ocr-box"
out=$(JRUN discord Sam "hi there" 2>&1); rc=$?
check "a message still sitting in the message box is reported as not sent (exit 1)" "[ $rc = 1 ] && ! grep -q '^Sent' <<<\"\$out\" && grep -q 'still in Discord' <<<\"\$out\""
printf 'Message @Sam\n' > "$RF/ocr-box"; printf 'here you qo\n' > "$RF/ocr"; rp_window "@Sam - Discord"
out=$(JRUN discord Sam "hi there" 2>&1); rc=$?
check "one misread word doesn't raise a false alarm" "[ $rc = 0 ] && grep -q '^Sent to Sam' <<<\"\$out\""

# ---- name aliases (made-up names): the name you say -> the name Discord shows
AL=$RH/.config/jarvis/discord-aliases.tsv
out=$(JRUN alias list 2>&1); rc=$?
check "alias list with no aliases file: says there are none (exit 0)" "[ $rc = 0 ] && grep -q 'No aliases yet' <<<\"\$out\""
out=$(JRUN alias add "Robin" '$Zed42' 2>&1); rc=$?
check "alias add writes one name<TAB>Discord name line and says so" "[ $rc = 0 ] && [ \"\$(cat '$AL')\" = \"\$(printf 'Robin\t\$Zed42')\" ] && grep -qF '\"Robin\" now opens the Discord chat with \"\$Zed42\"' <<<\"\$out\""
printf '# a comment\nKit\tKitty Q\n' >> "$AL"
JRUN alias add "ROBIN" '$Zed' >/dev/null
check "alias add for a name already there (any capitals) replaces it and keeps the other lines" "[ \"\$(grep -ci '^robin' '$AL')\" = 1 ] && grep -qxF \"\$(printf 'ROBIN\t\$Zed')\" '$AL' && grep -qx '# a comment' '$AL' && grep -qxF \"\$(printf 'Kit\tKitty Q')\" '$AL'"
out=$(JRUN alias list 2>&1)
check "alias list shows each name and its Discord name, not comments" "grep -qxF 'ROBIN → \$Zed' <<<\"\$out\" && grep -qxF 'Kit → Kitty Q' <<<\"\$out\" && ! grep -q comment <<<\"\$out\""
JRUN alias add "Robin" >/dev/null 2>&1; rc1=$?; JRUN alias add "$(printf 'Ro\tbin')" X >/dev/null 2>&1; rc2=$?
check "alias add without a Discord name, or with a tab in a name, is refused (exit 2)" "[ $rc1 = 2 ] && [ $rc2 = 2 ]"

out=$(JRUN discord robin "hi" --dry-run 2>&1)
check "--dry-run names the alias's Discord name it would search for (case-insensitive)" "grep -qF 'with \"robin\" (searched Discord for \"\$Zed\")' <<<\"\$out\""
rp_window '@$Zed - Discord'; printf '@$Zed\n' > "$RF/chat"
out=$(JRUN discord robin "hi there" 2>&1); rc=$?
check "an alias: it searches Discord for the Discord name, checks the header against it and sends" "[ $rc = 0 ] && grep -qxF 'wtype -- \$Zed' '$RF/keys.log' && ! grep -qxF 'wtype -- robin' '$RF/keys.log' && grep -q 'wtype -- here you go' '$RF/keys.log' && grep -q '^Sent to' <<<\"\$out\""
rp_window '@$Zed - Discord'; printf '@Somebody Else\n' > "$RF/chat"
out=$(JRUN discord Robin "hi there" 2>&1); rc=$?
check "an alias but the wrong chat opens: the safe stop still holds and says which name it searched for" "[ $rc = 1 ] && grep -qF 'instead of Robin (searched Discord for \"\$Zed\")' <<<\"\$out\" && ! grep -q 'wtype -- here you go' '$RF/keys.log'"
rp_window '@Kitty Q - Discord'; printf '@Kitty Q\n' > "$RF/chat"
out=$(JRUN read kit 2>&1); rc=$?
check "read uses the alias too" "[ $rc = 0 ] && grep -qxF 'wtype -- Kitty Q' '$RF/keys.log' && [ \"\$out\" = 'they said hi' ]"
rp_window '@Sam - Discord'; printf '@Sam\n' > "$RF/chat"
out=$(JRUN discord Sam "hi" 2>&1); rc=$?
check "a name with no alias is searched as it was said" "[ $rc = 0 ] && grep -qxF 'wtype -- Sam' '$RF/keys.log'"
printf 'Nova\t★★\n' > "$AL"; rp_window '@Anyone - Discord'; printf '@Anyone\n' > "$RF/chat"
out=$(JRUN discord nova "hi" 2>&1); rc=$?
check "a Discord name of only symbols can't match every chat: it stops" "[ $rc = 1 ] && ! grep -q 'wtype -- here you go' '$RF/keys.log'"
rm -rf "$RP"
