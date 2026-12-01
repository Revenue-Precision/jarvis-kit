# shellcheck shell=bash
# Sourced by tests/mac.sh (section 12): after installing, your own Terminal finds Jarvis's commands (one marked line in
# ~/.zprofile), the line is added only once, and uninstall takes it out and leaves the rest of the file.
HP=$T/home-path; mkdir -p "$HP"; printf '# my own line\nexport EDITOR=nano\n' > "$HP/.zprofile"
M env HOME="$HP" SHELL=/bin/zsh "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install-path.log" 2>&1
check "your Terminal finds Jarvis's commands: one marked line in ~/.zprofile, yours kept" "[ \"\$(grep -c '# added by jarvis-kit' '$HP/.zprofile')\" = 1 ] && grep -qF '\$HOME/.local/bin:\$HOME/.local/share/jarvis/mac/shims' '$HP/.zprofile' && grep -q 'my own line' '$HP/.zprofile'"
check "...so a new Terminal finds jarvis-mac, jarvis doctor and systemctl" "env -i HOME='$HP' PATH=/usr/bin:/bin bash -c '. \"\$HOME/.zprofile\"; command -v jarvis-mac && command -v jarvis && command -v systemctl' | grep -q 'shims/systemctl'"
M env HOME="$HP" SHELL=/bin/zsh "$KIT/install.sh" --yes --no-setup-voice --name Sam > /dev/null 2>&1
check "...added once, however often the installer runs (updates run it too)" "[ \"\$(grep -c '# added by jarvis-kit' '$HP/.zprofile')\" = 1 ]"
M env HOME="$HP" "$HP/.local/share/jarvis-kit/kit/bin/jarvis-kit" uninstall --yes > "$T/uninstall-path.log" 2>&1
check "uninstall takes the line out and leaves the rest of ~/.zprofile" "! grep -q 'added by jarvis-kit' '$HP/.zprofile' && grep -q 'my own line' '$HP/.zprofile' && grep -q 'EDITOR=nano' '$HP/.zprofile'"
