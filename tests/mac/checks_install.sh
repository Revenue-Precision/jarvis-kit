# shellcheck shell=bash
# Sourced by tests/mac.sh (section 12): after installing, your own Terminal finds Jarvis's commands (one marked line in
# ~/.zprofile, and in the login file bash reads, whatever $SHELL says), the line is added only once (updates add it
# where it is missing), doctor says when a new Terminal wouldn't find them, and uninstall takes it out and leaves the
# rest of each file.
HP=$T/home-path; mkdir -p "$HP"; printf '# my own line\nexport EDITOR=nano\n' > "$HP/.zprofile"
M env HOME="$HP" SHELL=/bin/zsh "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install-path.log" 2>&1
check "your Terminal finds Jarvis's commands: one marked line in ~/.zprofile, yours kept" "[ \"\$(grep -c '# added by jarvis-kit' '$HP/.zprofile')\" = 1 ] && grep -qF '\$HOME/.local/bin:\$HOME/.local/share/jarvis/mac/shims' '$HP/.zprofile' && grep -q 'my own line' '$HP/.zprofile'"
check "...so a new Terminal finds jarvis-mac, jarvis doctor and systemctl" "env -i HOME='$HP' PATH=/usr/bin:/bin bash -c '. \"\$HOME/.zprofile\"; command -v jarvis-mac && command -v jarvis && command -v systemctl' | grep -q 'shims/systemctl'"
check "...and bash's too, although \$SHELL said zsh when the installer ran (a home with no bash login file gets ~/.bash_profile)" "[ \"\$(grep -c '# added by jarvis-kit' '$HP/.bash_profile')\" = 1 ] && env -i HOME='$HP' PATH=/usr/bin:/bin bash -lc 'command -v jarvis-agents && command -v systemctl' | grep -q 'shims/systemctl' && grep -qxF 'pathline $HP/.bash_profile' '$HP/.local/share/jarvis-kit/manifest'"
M env HOME="$HP" SHELL=/bin/zsh "$KIT/install.sh" --yes --no-setup-voice --name Sam > /dev/null 2>&1
check "...added once, however often the installer runs (updates run it too)" "[ \"\$(grep -c '# added by jarvis-kit' '$HP/.zprofile')\" = 1 ] && [ \"\$(grep -c '# added by jarvis-kit' '$HP/.bash_profile')\" = 1 ]"
# an install from before bash got the line: the next update adds it
sed -i '/# added by jarvis-kit$/d' "$HP/.bash_profile"
M env HOME="$HP" SHELL=/bin/zsh "$KIT/install.sh" --yes --no-setup-voice --name Sam > /dev/null 2>&1
check "...and an update adds it where it is missing" "[ \"\$(grep -c '# added by jarvis-kit' '$HP/.bash_profile')\" = 1 ] && [ \"\$(grep -c '# added by jarvis-kit' '$HP/.zprofile')\" = 1 ]"
M env HOME="$HP" "$HP/.local/share/jarvis-kit/kit/bin/jarvis-kit" uninstall --yes > "$T/uninstall-path.log" 2>&1
check "uninstall takes the line out and leaves the rest of ~/.zprofile; the ~/.bash_profile it made goes" "! grep -q 'added by jarvis-kit' '$HP/.zprofile' && grep -q 'my own line' '$HP/.zprofile' && grep -q 'EDITOR=nano' '$HP/.zprofile' && [ ! -e '$HP/.bash_profile' ]"

# bash reads only the first of ~/.bash_profile, ~/.bash_login, ~/.profile: the line goes into that one
HQ=$T/home-path-profile; mkdir -p "$HQ"; printf '# my profile\nexport PAGER=less\n' > "$HQ/.profile"
M env HOME="$HQ" SHELL=/bin/zsh "$KIT/install.sh" --yes --no-setup-voice --name Sam > /dev/null 2>&1
check "bash, a home with only ~/.profile: the line goes there, and no ~/.bash_profile is made to hide it" "[ \"\$(grep -c '# added by jarvis-kit' '$HQ/.profile')\" = 1 ] && grep -q 'PAGER=less' '$HQ/.profile' && [ ! -e '$HQ/.bash_profile' ] && [ ! -e '$HQ/.bash_login' ] && env -i HOME='$HQ' PATH=/usr/bin:/bin bash -lc 'command -v jarvis-agents' | grep -q '$HQ/.local/bin/jarvis-agents'"
M env HOME="$HQ" "$KIT/bin/jarvis-kit" doctor > "$T/doctor-path.log" 2>&1
check "...doctor is content: a new Terminal finds Jarvis's commands" "! grep -q \"wouldn't find Jarvis's commands\" '$T/doctor-path.log'"
sed -i '/# added by jarvis-kit$/d' "$HQ/.profile"
M env HOME="$HQ" "$KIT/bin/jarvis-kit" doctor > "$T/doctor-path2.log" 2>&1
if env -i HOME="$HQ" PATH=/usr/bin:/bin bash -lc 'echo "$PATH"' 2>/dev/null | tr : '\n' | grep -qx "$HQ/.local/bin"; then
  # this computer's own login files (Omarchy's /etc/profile) put ~/.local/bin on PATH, so a new terminal does find them
  check "...doctor is still content: this system's own login files put ~/.local/bin on PATH" "! grep -q \"wouldn't find Jarvis's commands\" '$T/doctor-path2.log'"
else
check "...and says so, with the file to fix, when the line is gone" "grep -q \"a new Terminal window running bash wouldn't find Jarvis's commands (jarvis-agents, systemctl): run ./install.sh again from ~/Work/jarvis-kit (it adds one line to ~/.profile), or add this line to ~/.profile yourself: export PATH=\" '$T/doctor-path2.log'"
fi
M env HOME="$HQ" "$HQ/.local/share/jarvis-kit/kit/bin/jarvis-kit" uninstall --yes > /dev/null 2>&1
check "...uninstall leaves your ~/.profile as it was, and takes out the ~/.zprofile it made" "grep -q 'my profile' '$HQ/.profile' && grep -q 'PAGER=less' '$HQ/.profile' && [ ! -e '$HQ/.zprofile' ]"
HR=$T/home-path-bp; mkdir -p "$HR"; printf '# mine\n' > "$HR/.bash_profile"; printf '# not read by a bash login\n' > "$HR/.profile"
M env HOME="$HR" SHELL=/bin/bash "$KIT/install.sh" --yes --no-setup-voice --name Sam > /dev/null 2>&1
check "bash, a home with ~/.bash_profile: the line goes there (not into ~/.profile, which bash then doesn't read)" "[ \"\$(grep -c '# added by jarvis-kit' '$HR/.bash_profile')\" = 1 ] && grep -q '# mine' '$HR/.bash_profile' && ! grep -q 'jarvis-kit' '$HR/.profile' && [ \"\$(grep -c '# added by jarvis-kit' '$HR/.zprofile')\" = 1 ]"
M env HOME="$HR" "$HR/.local/share/jarvis-kit/kit/bin/jarvis-kit" uninstall --yes > /dev/null 2>&1
check "...uninstall keeps your ~/.bash_profile, without the line" "[ \"\$(cat '$HR/.bash_profile')\" = '# mine' ]"
