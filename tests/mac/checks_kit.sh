# shellcheck shell=bash
# Sourced by tests/mac.sh (section 12): files the kit no longer ships (install.sh). An update takes out the old
# agents command and its review units when the kit put them there and nobody changed them; a timer that was switched
# on is switched off and the agents review timer switched on in its place. On a pretend Mac (the systemctl stand-in
# makes LaunchAgents) and on Linux (a stand-in systemctl that records what it is asked).
# An "old" kit that still ships the files and a "new" one without them are both made from this kit, so the checks hold
# whichever of the two this kit is.
KO=$T/kit-old; KN=$T/kit-new; mkdir -p "$KO" "$KN"
# (not bytecode, and not ./.claude, where Claude Code keeps worktrees: a whole other copy of the kit)
for d in "$KO" "$KN"; do (cd "$KIT" && tar --exclude=.git --exclude='*/build' --exclude=__pycache__ --exclude=./.claude -cf - .) | tar -C "$d" -xf -; done
KB=modules/core/home/.local/bin; KU=modules/core/home/.config/systemd/user
if [ ! -f "$KO/$KB/jarvis-crew" ]; then   # the old kit: the command and its two units as they were
  printf '#!/usr/bin/env python3\nprint("your scheduled agents")\n' > "$KO/$KB/jarvis-crew"; chmod +x "$KO/$KB/jarvis-crew"
  printf '[Unit]\nDescription=Jarvis agents review\n[Service]\nType=oneshot\nExecStart=%%h/.local/bin/jarvis-crew council\n' > "$KO/$KU/jarvis-crew-council.service"
  printf '[Timer]\nOnCalendar=Mon..Fri 12:15\n[Install]\nWantedBy=timers.target\n' > "$KO/$KU/jarvis-crew-council.timer"
fi
rm -f "$KN/$KB/jarvis-crew" "$KN/$KU/jarvis-crew-council.service" "$KN/$KU/jarvis-crew-council.timer"   # the new kit
if [ ! -f "$KN/$KU/jarvis-agents-review.timer" ]; then
  printf '[Unit]\nDescription=Jarvis agents review\n[Service]\nType=oneshot\nExecStart=%%h/.local/bin/jarvis-agents review\n' > "$KN/$KU/jarvis-agents-review.service"
  printf '[Timer]\nOnCalendar=Mon..Fri 12:15\n[Install]\nWantedBy=timers.target\n' > "$KN/$KU/jarvis-agents-review.timer"
fi
sed -i 's/jarvis-crew-council\.timer/jarvis-agents-review.timer/' "$KN/modules/core/module.conf"
: > "$T/kit-keep"   # what `jarvis-kit update` hands install.sh: the files you changed (none here)
UPD=(--yes --no-systemd --no-plugins --no-live-background --no-setup-voice)

# ---- a Mac that had the review timer switched on
HK=$T/home-kit; mkdir -p "$HK"
MK() { env HOME="$HK" JARVIS_OS_OVERRIDE=Darwin PATH="$FAKE:$PATH" JARVIS_HS="$FAKE/hs" FAKE_STATE="$FAKE_STATE" "$@"; }
SCK() { MK env PATH="$HK/.local/share/jarvis/mac/shims:$FAKE:$PATH" systemctl --user "$@"; }
MK "$KO/install.sh" --yes --no-setup-voice --name Sam > "$T/install-kit-old.log" 2>&1
SCK enable --now jarvis-crew-council.timer >/dev/null 2>&1
check "before: the old kit put the old agents command and its review timer on the Mac, switched on" "[ -f '$HK/.local/bin/jarvis-crew' ] && SCK is-enabled --quiet jarvis-crew-council.timer && [ -f '$HK/Library/LaunchAgents/com.jarvis.jarvis-crew-council.plist' ]"
MK env JARVIS_KIT_KEEP="$T/kit-keep" JARVIS_KIT_UNITS_TEST=1 JARVIS_NOTIFY_DRYRUN=1 "$KN/install.sh" "${UPD[@]}" > "$T/install-kit-new.log" 2>&1
KS=$HK/.local/share/jarvis-kit
check "an update takes them out (the kit put them there, nobody changed them) and forgets them" "[ ! -e '$HK/.local/bin/jarvis-crew' ] && [ ! -e '$HK/.config/systemd/user/jarvis-crew-council.timer' ] && [ ! -e '$HK/.config/systemd/user/jarvis-crew-council.service' ] && ! grep -q 'jarvis-crew' '$KS/manifest' && ! grep -q 'jarvis-crew' '$KS/installed.sha256' && grep -q 'removed ~/.local/bin/jarvis-crew (the kit no longer has it)' '$T/install-kit-new.log'"
check "the switched-on review timer is switched off and the agents review switched on in its place (a LaunchAgent)" "! SCK is-enabled --quiet jarvis-crew-council.timer && SCK is-enabled --quiet jarvis-agents-review.timer && [ ! -e '$HK/Library/LaunchAgents/com.jarvis.jarvis-crew-council.plist' ] && [ -f '$HK/Library/LaunchAgents/com.jarvis.jarvis-agents-review.plist' ] && grep -qx 'unit jarvis-agents-review.timer' '$KS/manifest' && grep -q 'switched on jarvis-agents-review.timer in its place' '$T/install-kit-new.log'"
check "what the step did is written down for the update report, line by line" "grep -qx -- '- switched off jarvis-crew-council.timer' '$KS/retired.md' && grep -qx -- '- removed ~/.local/bin/jarvis-crew (the kit no longer has it)' '$KS/retired.md' && grep -qx -- '- switched on jarvis-agents-review.timer in its place' '$KS/retired.md'"
check "...and told from this update on: the jarvis-kit of the version before doesn't show it, so the step sends one notification" "jq -e 'select(.source == \"jarvis-kit\" and (.title | test(\"no longer ships\"))) | select(.message | test(\"removed ~/.local/bin/jarvis-crew\") and test(\"switched on jarvis-agents-review.timer\"))' '$HK/.local/state/jarvis/inbox.jsonl' >/dev/null"
MK env JARVIS_KIT_KEEP="$T/kit-keep" JARVIS_KIT_UNITS_TEST=1 JARVIS_NOTIFY_DRYRUN=1 "$KN/install.sh" "${UPD[@]}" > "$T/install-kit-new2.log" 2>&1
check "the next update has nothing more to take out (and nothing to tell)" "! grep -q 'Files the kit no longer ships' '$T/install-kit-new2.log' && SCK is-enabled --quiet jarvis-agents-review.timer && [ ! -e '$KS/retired.md' ] && [ \"\$(grep -c 'no longer ships' '$HK/.local/state/jarvis/inbox.jsonl')\" = 1 ]"

# ---- a Mac where you changed the review timer's time and switched it on: it can't run without its command, so it is
# switched off all the same; its file stays (yours), and its service and command stay with it; the new review takes over
HK3=$T/home-kit3; mkdir -p "$HK3"
SC3() { MK env HOME="$HK3" PATH="$HK3/.local/share/jarvis/mac/shims:$FAKE:$PATH" systemctl --user "$@"; }
MK env HOME="$HK3" "$KO/install.sh" --yes --no-setup-voice --name Sam > "$T/install-kit3-old.log" 2>&1
sed -i 's/12:15/08:40/' "$HK3/.config/systemd/user/jarvis-crew-council.timer"; SC3 daemon-reload >/dev/null 2>&1; SC3 enable --now jarvis-crew-council.timer >/dev/null 2>&1
MK env HOME="$HK3" JARVIS_KIT_KEEP="$T/kit-keep" JARVIS_KIT_UNITS_TEST=1 JARVIS_NOTIFY_DRYRUN=1 "$KN/install.sh" "${UPD[@]}" > "$T/install-kit3-new.log" 2>&1
check "a changed timer that was on: switched off, kept with its service and command, said plainly, the review switched on instead" "! SC3 is-enabled --quiet jarvis-crew-council.timer && [ ! -e '$HK3/Library/LaunchAgents/com.jarvis.jarvis-crew-council.plist' ] && grep -q '08:40' '$HK3/.config/systemd/user/jarvis-crew-council.timer' && [ -f '$HK3/.config/systemd/user/jarvis-crew-council.service' ] && [ -x '$HK3/.local/bin/jarvis-crew' ] && grep -q 'kept your ~/.config/systemd/user/jarvis-crew-council.timer (you changed it), and with it ~/.config/systemd/user/jarvis-crew-council.service and ~/.local/bin/jarvis-crew' '$T/install-kit3-new.log' && SC3 is-enabled --quiet jarvis-agents-review.timer && ! grep -q 'removed ~/' '$T/install-kit3-new.log'"
SC3 daemon-reload > "$T/kit3-reload.log" 2>&1
MK env HOME="$HK3" JARVIS_KIT_UNITS_TEST=1 "$KN/install.sh" --yes --no-setup-voice --name Sam > "$T/install-kit3-again.log" 2>&1   # an install, not an update
check "...nothing left that can't run (a reload has nothing to say), and a later install still knows the timer is yours" "! grep -q 'no ExecStart' '$T/kit3-reload.log' && grep -q 'kept your ~/.config/systemd/user/jarvis-crew-council.timer (you changed it)' '$T/install-kit3-again.log' && grep -q '08:40' '$HK3/.config/systemd/user/jarvis-crew-council.timer' && [ -x '$HK3/.local/bin/jarvis-crew' ]"

# ---- a Mac where the timer is on and may not be switched off here (systemctl not allowed: --no-systemd in a test HOME):
# all three stay, so it keeps working, and nothing else is switched on
HK4=$T/home-kit4; mkdir -p "$HK4"
SC4() { MK env HOME="$HK4" PATH="$HK4/.local/share/jarvis/mac/shims:$FAKE:$PATH" systemctl --user "$@"; }
MK env HOME="$HK4" "$KO/install.sh" --yes --no-setup-voice --name Sam > "$T/install-kit4-old.log" 2>&1
SC4 enable --now jarvis-crew-council.timer >/dev/null 2>&1
MK env HOME="$HK4" JARVIS_KIT_KEEP="$T/kit-keep" "$KN/install.sh" "${UPD[@]}" > "$T/install-kit4-new.log" 2>&1
check "a timer that couldn't be switched off: it stays on with its service and command, said plainly; no second review" "SC4 is-enabled --quiet jarvis-crew-council.timer && [ -f '$HK4/.config/systemd/user/jarvis-crew-council.service' ] && [ -x '$HK4/.local/bin/jarvis-crew' ] && grep -q 'kept ~/.config/systemd/user/jarvis-crew-council.timer, and with it ~/.config/systemd/user/jarvis-crew-council.service and ~/.local/bin/jarvis-crew: it is still switched on' '$T/install-kit4-new.log' && grep -q 'systemctl --user disable --now jarvis-crew-council.timer' '$T/install-kit4-new.log' && ! SC4 is-enabled --quiet jarvis-agents-review.timer && grep -q 'file $HK4/.local/bin/jarvis-crew' '$HK4/.local/share/jarvis-kit/manifest'"

# ---- a Mac whose Jarvis Chat is still the one that runs jarvis-crew: the command stays until the app is updated
HK5=$T/home-kit5; mkdir -p "$HK5"
APPB="$HK5/Applications/Jarvis Chat.app/Contents/MacOS"; mkdir -p "$APPB"
printf 'binary\0runs jarvis-crew list --json\0' > "$APPB/jarvis-chat"
MK env HOME="$HK5" "$KO/install.sh" --yes --no-setup-voice --name Sam > "$T/install-kit5-old.log" 2>&1
MK env HOME="$HK5" JARVIS_KIT_KEEP="$T/kit-keep" JARVIS_KIT_UNITS_TEST=1 "$KN/install.sh" "${UPD[@]}" > "$T/install-kit5-new.log" 2>&1
check "the Jarvis Chat here still uses jarvis-crew: it stays, and the update says to run jarvis-kit apps; its timer and service go" "[ -x '$HK5/.local/bin/jarvis-crew' ] && grep -q 'kept ~/.local/bin/jarvis-crew for now: the Jarvis Chat on this computer still uses it. Run jarvis-kit apps' '$T/install-kit5-new.log' && [ ! -e '$HK5/.config/systemd/user/jarvis-crew-council.timer' ] && [ ! -e '$HK5/.config/systemd/user/jarvis-crew-council.service' ]"
printf 'binary\0jarvis-agents --view agents\0' > "$APPB/jarvis-chat"   # jarvis-kit apps: the new Jarvis Chat
FOPEN=$T/fake-chat-open; mkdir -p "$FOPEN"   # ...but the one open was started two hours ago, before it
printf '#!/bin/sh\n[ "$*" = "-x jarvis-chat" ] && echo 4242\n' > "$FOPEN/pgrep"
printf '#!/bin/sh\ncase "$*" in *etime=*4242*) echo "   02:00:00" ;; esac\n' > "$FOPEN/ps"; chmod +x "$FOPEN/pgrep" "$FOPEN/ps"
MK env HOME="$HK5" PATH="$FOPEN:$FAKE:$PATH" JARVIS_KIT_KEEP="$T/kit-keep" JARVIS_KIT_UNITS_TEST=1 "$KN/install.sh" "${UPD[@]}" > "$T/install-kit5-open.log" 2>&1
check "...while the Jarvis Chat open on the Mac started before the new one was installed, it still stays (quit and reopen)" "[ -x '$HK5/.local/bin/jarvis-crew' ] && grep -q 'kept ~/.local/bin/jarvis-crew for now: the Jarvis Chat open on this computer started before the new one was installed' '$T/install-kit5-open.log'"
FCLOSED=$T/fake-chat-closed; mkdir -p "$FCLOSED"   # no Jarvis Chat open: the real one on the Mac running the tests must not count
printf '#!/bin/sh\nexit 1\n' > "$FCLOSED/pgrep"; chmod +x "$FCLOSED/pgrep"
MK env HOME="$HK5" PATH="$FCLOSED:$FAKE:$PATH" JARVIS_KIT_KEEP="$T/kit-keep" JARVIS_KIT_UNITS_TEST=1 "$KN/install.sh" "${UPD[@]}" > "$T/install-kit5-new2.log" 2>&1
check "...and the update after the new Jarvis Chat takes it out" "[ ! -e '$HK5/.local/bin/jarvis-crew' ] && grep -q 'removed ~/.local/bin/jarvis-crew' '$T/install-kit5-new2.log' && ! grep -q 'jarvis-crew' '$HK5/.local/share/jarvis-kit/manifest'"

# ---- a Mac where you changed the old command and never switched the timer on
HK2=$T/home-kit2; mkdir -p "$HK2"
MK env HOME="$HK2" "$KO/install.sh" --yes --no-setup-voice --name Sam > "$T/install-kit2-old.log" 2>&1
echo '# my change' >> "$HK2/.local/bin/jarvis-crew"
MK env HOME="$HK2" JARVIS_KIT_KEEP="$T/kit-keep" JARVIS_KIT_UNITS_TEST=1 "$KN/install.sh" "${UPD[@]}" > "$T/install-kit2-new.log" 2>&1
check "a file you changed stays and is named; a timer that was off just goes, and nothing is switched on" "grep -q '# my change' '$HK2/.local/bin/jarvis-crew' && grep -q 'kept your ~/.local/bin/jarvis-crew: you changed it' '$T/install-kit2-new.log' && [ ! -e '$HK2/.config/systemd/user/jarvis-crew-council.timer' ] && ! grep -qx 'jarvis-agents-review.timer' '$HK2/.local/state/jarvis/mac/units-enabled'"

# ---- Linux: the same update, with a stand-in systemctl
FS=$T/fake-sysd; mkdir -p "$FS"
cat > "$FS/systemctl" <<'EOF'
#!/bin/bash
echo "$*" >> "$FAKE_STATE/kit-systemctl.log"
case "$*" in *is-enabled*jarvis-crew-council.timer*) [ -e "$FAKE_STATE/kit-council-off" ] && exit 1; exit 0 ;; *is-enabled*) exit 1 ;; esac
case "$*" in *disable*jarvis-crew-council.timer*) touch "$FAKE_STATE/kit-council-off" ;; esac
exit 0
EOF
chmod +x "$FS/systemctl"; rm -f "$FAKE_STATE/kit-systemctl.log" "$FAKE_STATE/kit-council-off"
HL=$T/home-kit-linux; mkdir -p "$HL"
env HOME="$HL" PATH="$FS:$PATH" "$KO/install.sh" --yes --no-setup-voice --name Sam > "$T/install-kitl-old.log" 2>&1
env HOME="$HL" PATH="$FS:$PATH" JARVIS_KIT_KEEP="$T/kit-keep" JARVIS_KIT_UNITS_TEST=1 "$KN/install.sh" "${UPD[@]}" > "$T/install-kitl-new.log" 2>&1
check "Linux: the switched-on timer is switched off before its file goes, then the agents review switched on" "[ ! -e '$HL/.local/bin/jarvis-crew' ] && [ ! -e '$HL/.config/systemd/user/jarvis-crew-council.timer' ] && grep -n '' '$FAKE_STATE/kit-systemctl.log' | awk -F: '/disable --now jarvis-crew-council.timer/{d=\$1} /daemon-reload/{if(d)r=\$1} /enable --now jarvis-agents-review.timer/{e=\$1} END{exit !(d && r>d && e>r)}'"
# Linux, through `jarvis-kit update` itself, with the Jarvis Chat of the version before on PATH (it runs jarvis-crew):
# the command stays for now, and the update's report and its one notification say what the step did
KG=$T/kit-git; HL3=$T/home-kit-linux3; FCH=$T/fake-chat-old; mkdir -p "$KG/src" "$HL3" "$FCH"
printf '#!/bin/sh\n# the Agents tab runs: jarvis-crew list --json\nexit 0\n' > "$FCH/jarvis-chat"; chmod +x "$FCH/jarvis-chat"
(cd "$KO" && tar -cf - .) | tar -C "$KG/src" -xf -
git -C "$KG/src" init -q -b main && git -C "$KG/src" add -A && git -C "$KG/src" -c user.name=t -c user.email=t@example.com commit -qm old
git clone -q --bare "$KG/src" "$KG/origin.git" && git clone -q "$KG/origin.git" "$KG/clone"
rm -f "$FAKE_STATE/kit-council-off"   # the stand-in systemctl: the old review timer is switched on again
(cd "$KG/clone" && env HOME="$HL3" PATH="$FCH:$FS:$PATH" ./install.sh --yes --no-setup-voice --name Sam > "$T/install-kitg-old.log" 2>&1)
find "$KG/src" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +; (cd "$KN" && tar -cf - .) | tar -C "$KG/src" -xf -
git -C "$KG/src" add -A && git -C "$KG/src" -c user.name=t -c user.email=t@example.com commit -qm new && git -C "$KG/src" push -q "$KG/origin.git" main
env HOME="$HL3" PATH="$HL3/.local/bin:$FCH:$FS:$PATH" JARVIS_KIT_UNITS_TEST=1 JARVIS_NOTIFY_DRYRUN=1 "$HL3/.local/bin/jarvis-kit" update --quiet > "$T/kitg-update.log" 2>&1; rc=$?
R3=$HL3/.local/share/jarvis-kit/last-update.md
check "Linux update: an older Jarvis Chat still runs jarvis-crew, so it stays; the timer and service go, the review takes over" "[ $rc = 0 ] && [ -x '$HL3/.local/bin/jarvis-crew' ] && [ ! -e '$HL3/.config/systemd/user/jarvis-crew-council.timer' ] && [ ! -e '$HL3/.config/systemd/user/jarvis-crew-council.service' ] && grep -q 'enable --now jarvis-agents-review.timer' '$FAKE_STATE/kit-systemctl.log'"
check "...the update's report has the step: removed, kept (and why), switched on" "grep -qx '## Files the kit no longer ships' '$R3' && grep -q -- '^- removed ~/.config/systemd/user/jarvis-crew-council.timer' '$R3' && grep -q -- '^- kept ~/.local/bin/jarvis-crew for now: the Jarvis Chat on this computer still uses it. Run jarvis-kit apps' '$R3' && grep -q -- '^- switched on jarvis-agents-review.timer in its place' '$R3'"
check "...and one notification points to it (install.sh sends none of its own when jarvis-kit reports it)" "[ \"\$(grep -c 'no longer ships' '$HL3/.local/state/jarvis/inbox.jsonl')\" = 1 ] && jq -e 'select(.title == \"Jarvis updated\") | select(.message | test(\"files the kit no longer ships\"))' '$HL3/.local/state/jarvis/inbox.jsonl' >/dev/null"
rm -rf "$KG"
HL2=$T/home-kit-linux2; mkdir -p "$HL2"; rm -f "$FAKE_STATE/kit-systemctl.log"
# bytecode a script left in the kit, and Claude Code's own folder (worktrees) in the clone: never installed
mkdir -p "$KN/$KB/__pycache__" "$KN/.claude/worktrees/x"; touch "$KN/$KB/__pycache__/jarvis-agents.cpython-312.pyc" "$KN/$KB/stray.pyc" "$KN/.claude/worktrees/x/install.sh"
env HOME="$HL2" PATH="$FS:$PATH" "$KN/install.sh" --yes --no-setup-voice --name Sam > "$T/install-kitl-fresh.log" 2>&1
check "Linux: an install that never had them sees nothing of this" "! grep -q 'Files the kit no longer ships' '$T/install-kitl-fresh.log' && ! grep -q 'jarvis-crew' '$FAKE_STATE/kit-systemctl.log' 2>/dev/null"
check "no __pycache__ or .pyc from the kit is installed (nor in the kit's own copy), and no ./.claude in that copy" "[ -x '$HL2/.local/bin/jarvis-agents' ] && [ -z \"\$(find '$HL2' -name __pycache__ -o -name '*.pyc')\" ] && [ -f '$HL2/.local/share/jarvis-kit/kit/install.sh' ] && [ ! -e '$HL2/.local/share/jarvis-kit/kit/.claude' ] && ! grep -q 'pyc\\|pycache' '$HL2/.local/share/jarvis-kit/manifest' '$HL2/.local/share/jarvis-kit/installed.sha256'"
rm -rf "$KO" "$KN"
