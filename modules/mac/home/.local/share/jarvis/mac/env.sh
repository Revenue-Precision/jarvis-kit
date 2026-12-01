# Jarvis on macOS: the PATH kit scripts run with (GNU tools from Homebrew, then the kit's stand-ins for Linux commands).
# Sourced by jrun (how every kit script starts on a Mac), install.sh, bin/jarvis-kit and the LaunchAgents.
# Does nothing off macOS. Must stay valid for /bin/bash 3.2 and sh.
case "${JARVIS_OS_OVERRIDE:-$(uname -s)}" in Darwin) ;; *) return 0 2>/dev/null || exit 0 ;; esac
# Something may have put other folders in front since this last ran (a login shell does: macOS's path_helper moves
# /usr/bin and friends to the front). Then the kit's folders go in front again.
case "$PATH" in "$HOME/.local/share/jarvis/mac/shims:"*) ;; *) JARVIS_MAC_ENV= ;; esac
if [ -z "${JARVIS_MAC_ENV:-}" ]; then
  JARVIS_BREW=${JARVIS_BREW:-}
  if [ -z "$JARVIS_BREW" ]; then
    for _jp in /opt/homebrew /usr/local; do [ -x "$_jp/bin/brew" ] && { JARVIS_BREW=$_jp; break; }; done
  fi
  _jp="$HOME/.local/share/jarvis/mac/shims"
  if [ -n "$JARVIS_BREW" ]; then
    for _jf in coreutils gnu-sed findutils gawk grep; do
      [ -d "$JARVIS_BREW/opt/$_jf/libexec/gnubin" ] && _jp="$_jp:$JARVIS_BREW/opt/$_jf/libexec/gnubin"
    done
    _jp="$_jp:$HOME/.local/bin:$HOME/.claude/local:$JARVIS_BREW/bin"
  else
    _jp="$_jp:$HOME/.local/bin:$HOME/.claude/local"
  fi
  # A terminal's PATH has folders that Hammerspoon and launchd never see (/usr/local/bin, nvm, pnpm, bun ...), and
  # claude, node or gh may live in one of them. The installer saves the terminal's folders in ~/.config/jarvis/mac-path
  # (one line); they go last, so nothing of the kit's is shadowed. Run ./install.sh again from Terminal to refresh it.
  _jx=""
  if [ -r "$HOME/.config/jarvis/mac-path" ]; then IFS= read -r _jx < "$HOME/.config/jarvis/mac-path" || :; fi
  _jx=${_jx%:}
  case ":$PATH:$_jx:" in *":/usr/local/bin:"*) ;; *) _jx="${_jx:+$_jx:}/usr/local/bin" ;; esac
  PATH="$_jp:$PATH${_jx:+:$_jx}"
  JARVIS_MAC_ENV=1
  export PATH JARVIS_BREW JARVIS_MAC_ENV
  unset _jp _jf _jx
fi
# Hammerspoon and launchd start things with no locale. Without one, pbcopy and pbpaste turn "é" and "’" into rubbish and
# bash counts bytes, not characters. Whatever a terminal set is kept; otherwise UTF-8 (every Mac has this locale).
if [ -z "${LC_ALL:-}${LC_CTYPE:-}${LANG:-}" ] && [ -d /usr/share/locale/en_US.UTF-8 ]; then
  LC_CTYPE=en_US.UTF-8; export LC_CTYPE
fi
