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
printf '#!/bin/sh\ncat "$RF/ocr"\n' > "$RF/tesseract"
printf '#!/bin/sh\nexit 0\n' > "$RF/magick"; cp "$RF/magick" "$RF/sleep"
printf '#!/bin/sh\necho "notify $*" >> "$RF/keys.log"\n' > "$RF/notify-send"
printf '#!/bin/sh\necho '"'"'{"chat": "@Sam", "last": "hi", "reply": "here you go"}'"'"'\n' > "$RH/.local/bin/jarvis-claude"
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
rp_window "(2) Discord | @Sam"; printf 'Message @Sam\na.zip 1 KB   b file.zip 1 KB\n' > "$RF/ocr"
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

rp_window "@Sam - Discord"
out=$(JRUN discord Sam "hi there" 2>&1); rc=$?
check "text only still works as before (no clipboard, no OCR; the app's title form is fine)" "[ $rc = 0 ] && grep -q 'Sent to Sam: \"here you go\"' <<<\"\$out\" && ! grep -q wl-copy '$RF/keys.log' && grep -q 'wtype -- here you go' '$RF/keys.log'"
rm -rf "$RP"
